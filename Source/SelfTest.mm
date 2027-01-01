#import "SelfTest.h"
#import "LocalServer.h"
#import "Memo.h"
#import <arpa/inet.h>
#import <sys/socket.h>

static const NSTimeInterval kLoadTimeout = 10;
static const NSTimeInterval kTotalTimeout = 50;
static int gFailures = 0;

static void Check(NSString* name, BOOL ok, NSString* detail) {
    printf("  %s %s: %s\n", ok ? "ok  " : "FAIL", name.UTF8String, detail.UTF8String ?: "");
    if (!ok) gFailures++;
}

static void Finish() {
    printf("%s (실패 %d개)\n", gFailures ? "FAILED" : "PASSED", gFailures);
    fflush(stdout);
    exit(gFailures ? 1 : 0);
}

static void WaitUntilReady(GameView* game, NSDate* deadline, void (^done)(void)) {
    if (game.ready) return done();
    if (deadline.timeIntervalSinceNow < 0) {
        Check(@"게임 로딩", NO, game.lastError ?: @"시간 초과");
        Finish();
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        WaitUntilReady(game, deadline, done);
    });
}

static void Load(GameView* game, NSURL* games, NSString* name, void (^done)(void)) {
    [game loadGame:[games URLByAppendingPathComponent:[name stringByAppendingString:@"/index.html"]]];
    WaitUntilReady(game, [NSDate dateWithTimeIntervalSinceNow:kLoadTimeout], done);
}

#pragma mark - 시간 제어

static void RunTimeControl(GameView* game, NSURL* games, NSString* name, NSString* script, NSArray<NSString*>* modes,
                           NSUInteger index, NSString* previousFinal) {
    if (index == modes.count) Finish();
    Load(game, games, name, ^{
        [game.webView callAsyncJavaScript:script
                                arguments:@{@"game" : name, @"mode" : modes[index]}
                                  inFrame:nil
                           inContentWorld:WKContentWorld.pageWorld
                        completionHandler:^(id result, NSError* error) {
            printf("[%s / %s]\n", name.UTF8String, modes[index].UTF8String);
            if (error) Check(@"스크립트", NO, error.userInfo.description);
            for (NSDictionary* check in result[@"checks"]) Check(check[@"name"], [check[@"ok"] boolValue], check[@"detail"]);
            if (game.lastError) Check(@"게임 오류 없음", NO, game.lastError);
            // 같은 게임을 두 번 재실행한 최종 상태는 같아야 한다.
            NSString* final = result[@"final"];
            if (final && previousFinal) Check(@"재실행 결과 일치", [final isEqual:previousFinal], final);
            RunTimeControl(game, games, name, script, modes, index + 1, final);
        }];
    });
}

#pragma mark - 서버

// 주소 정리 없이 요청을 그대로 보내 "../" 같은 경로도 시험한다.
static NSString* RawRequest(uint16_t port, NSString* request) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    sockaddr_in address = {};
    address.sin_family = AF_INET;
    address.sin_port = htons(port);
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    timeval timeout = {3, 0};
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof timeout);
    NSMutableData* reply = [NSMutableData data];
    if (connect(fd, (sockaddr*)&address, sizeof address) == 0) {
        NSData* bytes = [request dataUsingEncoding:NSUTF8StringEncoding];
        send(fd, bytes.bytes, bytes.length, 0);
        char buffer[4096];
        for (ssize_t n; (n = recv(fd, buffer, sizeof buffer, 0)) > 0;) [reply appendBytes:buffer length:n];
    }
    close(fd);
    return [[NSString alloc] initWithData:reply encoding:NSUTF8StringEncoding] ?: @"";
}

static void RunServerChecks(NSURL* temp, void (^done)(void)) {
    printf("[로컬 서버]\n");
    NSFileManager* files = NSFileManager.defaultManager;
    NSURL* root = [temp URLByAppendingPathComponent:@"game"];
    [files createDirectoryAtURL:[root URLByAppendingPathComponent:@"sub"] withIntermediateDirectories:YES attributes:nil error:nil];
    NSDictionary* contents = @{
        @"game/index.html" : @"INDEX", @"game/sub/index.html" : @"SUB", @"game/한글 파일.js" : @"KOREAN",
        @"game/data.bin" : @"0123456789", @"game/.env" : @"SECRET", @"game-secret.txt" : @"SECRET",
    };
    for (NSString* name in contents) {
        [contents[name] writeToURL:[temp URLByAppendingPathComponent:name] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
    [files createSymbolicLinkAtURL:[root URLByAppendingPathComponent:@"link.txt"]
                withDestinationURL:[temp URLByAppendingPathComponent:@"game-secret.txt"] error:nil];

    LocalServer* server = [[LocalServer alloc] initWithRoot:root];
    [server startWithCompletion:^(NSURL* url) {
        if (!url) {
            Check(@"서버 시작", NO, @"실패");
            Finish();
        }
        uint16_t port = url.port.unsignedShortValue;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSString* host = [NSString stringWithFormat:@"127.0.0.1:%u", port];
            NSArray<NSArray<NSString*>*>* cases = @[
                // 이름, 요청 첫 줄, 추가 헤더, Host, 기대 상태, 포함해야 할 내용
                @[ @"폴더의 index.html", @"GET / HTTP/1.1", @"", host, @"200", @"INDEX" ],
                @[ @"한글 파일 이름", @"GET /%ED%95%9C%EA%B8%80%20%ED%8C%8C%EC%9D%BC.js?v=1 HTTP/1.1", @"", host, @"200", @"KOREAN" ],
                @[ @"구간 요청", @"GET /data.bin HTTP/1.1", @"Range: bytes=2-4\r\n", host, @"206", @"\r\n\r\n234" ],
                @[ @"끝부분 요청", @"GET /data.bin HTTP/1.1", @"Range: bytes=-3\r\n", host, @"206", @"\r\n\r\n789" ],
                @[ @"잘못된 구간", @"GET /data.bin HTTP/1.1", @"Range: bytes=50-\r\n", host, @"416", @"" ],
                @[ @"하위 폴더 이동", @"GET /sub HTTP/1.1", @"", host, @"301", @"/sub/" ],
                @[ @"없는 파일", @"GET /none.js HTTP/1.1", @"", host, @"404", @"" ],
                @[ @"숨김 파일 차단", @"GET /.env HTTP/1.1", @"", host, @"404", @"" ],
                @[ @"상위 폴더 차단", @"GET /../game-secret.txt HTTP/1.1", @"", host, @"404", @"" ],
                @[ @"인코딩한 상위 폴더 차단", @"GET /%2e%2e/game-secret.txt HTTP/1.1", @"", host, @"404", @"" ],
                @[ @"폴더 밖 링크 차단", @"GET /link.txt HTTP/1.1", @"", host, @"404", @"" ],
                @[ @"다른 도메인 차단", @"GET / HTTP/1.1", @"", @"evil.example", @"403", @"" ],
                @[ @"쓰기 요청 차단", @"POST / HTTP/1.1", @"", host, @"405", @"" ],
            ];
            for (NSArray<NSString*>* c in cases) {
                NSString* reply = RawRequest(port, [NSString stringWithFormat:@"%@\r\nHost: %@\r\n%@\r\n", c[1], c[3], c[2]]);
                BOOL ok = [reply hasPrefix:[@"HTTP/1.1 " stringByAppendingString:c[4]]] &&
                          (!c[5].length || [reply containsString:c[5]]) && ![reply containsString:@"SECRET"];
                Check(c[0], ok, [reply componentsSeparatedByString:@"\r\n"][0]);
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                [server stop];
                done();
            });
        });
    }];
}

#pragma mark - 메모

static BOOL IsRed(NSBitmapImageRep* image, NSPoint point, CGFloat scale) {
    NSColor* color = [[image colorAtX:point.x * scale y:point.y * scale] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    return color.redComponent > 0.7 && color.greenComponent < 0.45 && color.blueComponent < 0.45;
}

static void RunMemoChecks(GameView* game, NSURL* games, NSURL* temp, void (^done)(void)) {
    Load(game, games, @"css-targets", ^{
        printf("[메모]\n");
        __weak GameView* weakGame = game;
        game.onPick = ^(GamePick* pick) {
            GameView* game = weakGame;
            game.onPick = nil;
            Check(@"HTML 요소 선택", [pick.target[@"selector"] containsString:@"button.target"] && pick.frame == 1, pick.target[@"selector"]);
            Check(@"애니메이션 정보", [pick.target[@"styles"][@"animation"] isEqual:@"cross 3s"], pick.target[@"styles"][@"animation"]);
            [game captureForPick:pick completion:^(NSData* png) {
                NSBitmapImageRep* image = png ? [NSBitmapImageRep imageRepWithData:png] : nil;
                CGFloat scale = image.pixelsWide / game.webView.bounds.size.width;
                BOOL marked = IsRed(image, NSMakePoint(pick.position.x, pick.position.y - 12), scale) &&
                              !IsRed(image, pick.position, scale);
                Check(@"스크린샷에 클릭 위치 표시", marked, [NSString stringWithFormat:@"%ld×%ld", image.pixelsWide, image.pixelsHigh]);

                NSURL* directory = [temp URLByAppendingPathComponent:@"projects"];
                MemoStore* store = [[MemoStore alloc] initWithGameFile:game.gameFile directory:directory];
                Memo* memo = [[Memo alloc] init];
                memo.createdAt = NSDate.date;
                memo.pick = pick;
                memo.text = @"원을 더 크게\n\"2배\" 정도";
                memo.keep = @"이동 속도";
                memo.included = YES;
                Memo* excluded = [[Memo alloc] init];
                excluded.createdAt = NSDate.date;
                excluded.pick = [[GamePick alloc] init];
                excluded.text = @"제외할 메모";
                excluded.keep = @"";
                NSError* error = nil;
                BOOL saved = [store save:memo screenshot:png error:&error] && [store save:excluded screenshot:nil error:&error];
                Check(@"메모 저장", saved && memo.number == 1 && excluded.number == 2, error.localizedDescription ?: store.folder.lastPathComponent);

                MemoStore* reopened = [[MemoStore alloc] initWithGameFile:game.gameFile directory:directory];
                Memo* loaded = reopened.memos.firstObject;
                BOOL same = reopened.memos.count == 2 && [loaded.text isEqual:memo.text] && [loaded.keep isEqual:memo.keep] &&
                            NSEqualPoints(loaded.pick.position, pick.position) && [loaded.pick.target isEqual:pick.target] &&
                            loaded.included && !reopened.memos[1].included;
                Check(@"다시 열어도 같은 메모", same, [NSString stringWithFormat:@"%lu개", reopened.memos.count]);

                NSURL* request = [reopened exportRequest:&error];
                NSString* text = request ? [NSString stringWithContentsOfURL:request encoding:NSUTF8StringEncoding error:nil] : nil;
                NSURL* copy = [request.URLByDeletingLastPathComponent URLByAppendingPathComponent:@"memo-1.png"];
                BOOL complete = [text containsString:@"> 원을 더 크게\n> \"2배\" 정도"] && [text containsString:@"> 이동 속도"] &&
                                [text containsString:pick.target[@"selector"]] && [text containsString:copy.path] &&
                                [text containsString:game.gameFile.URLByDeletingLastPathComponent.path] &&
                                ![text containsString:@"제외할 메모"] && [NSFileManager.defaultManager fileExistsAtPath:copy.path];
                Check(@"요청문 내보내기", complete, error.localizedDescription ?: request.lastPathComponent);
                done();
            }];
        };
        [game.webView evaluateJavaScript:@"{const r=document.querySelector('.target').getBoundingClientRect();"
                                         @"__editorClock.pick(r.x+r.width/2,r.y+r.height/2)}"
                       completionHandler:nil];
    });
}

static void RunCanvasPickCheck(GameView* game, NSURL* games, void (^done)(void)) {
    Load(game, games, @"canvas-dodge", ^{
        __weak GameView* weakGame = game;
        game.onPick = ^(GamePick* pick) {
            GameView* game = weakGame;
            game.onPick = nil;
            NSArray* position = pick.target[@"canvasPosition"];
            BOOL ok = labs([position[0] integerValue] - 160) <= 1 && labs([position[1] integerValue] - 360) <= 1;
            Check(@"크기가 바뀐 Canvas의 좌표", ok, [position componentsJoinedByString:@", "]);
            done();
        };
        // 화면에서는 절반 크기로 줄여도 게임 코드의 좌표로 바뀌어야 한다.
        [game.webView evaluateJavaScript:@"{const c=document.getElementById('game');c.style.width='320px';"
                                         @"const r=c.getBoundingClientRect();__editorClock.pick(r.x+r.width/4,r.y+r.height*3/4)}"
                       completionHandler:nil];
    });
}

#pragma mark - 실행

NSArray<NSString*>* SelfTestNames(void) {
    return @[ @"canvas-dodge", @"css-targets", @"module-catch", @"import-memo" ];
}

void RunSelfTest(GameView* game, NSURL* games, NSString* name) {
    setvbuf(stdout, nullptr, _IOLBF, 0);
    if (![SelfTestNames() containsObject:name]) {
        Check(@"검증 이름", NO, name);
        Finish();
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kTotalTimeout * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        BOOL visible = (game.webView.window.occlusionState & NSWindowOcclusionStateVisible) != 0;
        Check(@"시간 안에 완료", NO, [NSString stringWithFormat:@"%@, ready=%d, frame=%ld, 창 보임=%@",
              game.gameFile.URLByDeletingLastPathComponent.lastPathComponent, game.ready, (long)game.frame, visible ? @"예" : @"아니요"]);
        Finish();
    });

    if ([name isEqual:@"import-memo"]) {
        NSURL* temp = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
        RunServerChecks(temp, ^{
            RunMemoChecks(game, games, temp, ^{
                RunCanvasPickCheck(game, games, ^{
                    [NSFileManager.defaultManager removeItemAtURL:temp error:nil];
                    Finish();
                });
            });
        });
        return;
    }
    NSURL* url = [NSBundle.mainBundle URLForResource:@"selftest" withExtension:@"js" subdirectory:@"Tests"];
    NSString* script = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:nil];
    if (!script) {
        Check(@"selftest.js 읽기", NO, url.path);
        Finish();
    }
    // 모듈 게임은 파일을 불러오는 실제 시간에 따라 시작 프레임이 달라 재실행 비교에서 제외한다.
    BOOL replays = ![name isEqual:@"module-catch"];
    RunTimeControl(game, games, name, script, replays ? @[ @"checks", @"replay", @"replay" ] : @[ @"checks" ], 0, nil);
}

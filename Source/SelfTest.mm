#import "SelfTest.h"
#import "Fonts.h"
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

// 인코딩별로 저장한 파일을 다시 읽어 같은 글인지 확인한다.
static void RunEncodingChecks(MemoStore* store) {
    NSDictionary<NSString*, NSArray*>* expected = @{
        // 읽을 때 쓸 인코딩, 파일 맨 앞의 표시
        @"utf-8" : @[ @(NSUTF8StringEncoding), @"" ],
        @"utf-8-bom" : @[ @(NSUTF8StringEncoding), @"efbbbf" ],
        @"utf-16le" : @[ @(NSUTF16LittleEndianStringEncoding), @"fffe" ],
        @"utf-32le" : @[ @(NSUTF32LittleEndianStringEncoding), @"fffe0000" ],
        @"cp949" : @[ @(CFStringConvertEncodingToNSStringEncoding(kCFStringEncodingDOSKorean)), @"" ],
    };
    for (RequestEncoding* encoding in RequestEncoding.all) {
        NSString* text = nil;
        NSArray<NSString*>* unsupported = nil;
        NSURL* file = [store exportRequestWithEncoding:encoding text:&text unsupported:&unsupported error:nil];
        NSData* data = file ? [NSData dataWithContentsOfURL:file] : nil;
        NSString* mark = expected[encoding.identifier][1];
        NSMutableString* head = [NSMutableString string];
        for (NSUInteger i = 0; i < mark.length / 2 && i < data.length; i++) [head appendFormat:@"%02x", ((const uint8_t*)data.bytes)[i]];
        NSData* body = [data subdataWithRange:NSMakeRange(mark.length / 2, data.length - mark.length / 2)];
        NSString* read = [[NSString alloc] initWithData:body encoding:[expected[encoding.identifier][0] unsignedIntegerValue]];
        Check([@"인코딩 " stringByAppendingString:encoding.identifier], [head isEqual:mark] && [read isEqual:text],
              [NSString stringWithFormat:@"%lu바이트", data.length]);
    }

    RequestEncoding* cp949 = RequestEncoding.all[4];
    NSString* decomposed = @"한글 폴더".decomposedStringWithCanonicalMapping;
    Check(@"나뉜 한글을 합쳐 CP949로 저장", [cp949 encode:decomposed] != nil, @"");
    Memo* memo = store.memos[0];
    memo.text = @"점프할 때 🎮 표시";
    NSURL* exports = [store.folder URLByAppendingPathComponent:@"exports"];
    NSUInteger before = [NSFileManager.defaultManager contentsOfDirectoryAtPath:exports.path error:nil].count;
    NSString* text = nil;
    NSArray<NSString*>* unsupported = nil;
    NSURL* file = [store exportRequestWithEncoding:cp949 text:&text unsupported:&unsupported error:nil];
    NSUInteger after = [NSFileManager.defaultManager contentsOfDirectoryAtPath:exports.path error:nil].count;
    Check(@"담을 수 없는 글자를 알리고 중단", !file && [unsupported isEqual:@[ @"🎮" ]] && before == after,
          [unsupported componentsJoinedByString:@" "]);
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

                NSString* copied = nil;
                NSArray<NSString*>* unsupported = nil;
                NSURL* request = [reopened exportRequestWithEncoding:RequestEncoding.all[0] text:&copied unsupported:&unsupported error:&error];
                NSString* text = request ? [NSString stringWithContentsOfURL:request encoding:NSUTF8StringEncoding error:nil] : nil;
                NSURL* copy = [request.URLByDeletingLastPathComponent URLByAppendingPathComponent:@"memo-1.png"];
                BOOL complete = [text containsString:@"> 원을 더 크게\n> \"2배\" 정도"] && [text containsString:@"> 이동 속도"] &&
                                [text containsString:pick.target[@"selector"]] && [text containsString:copy.path] &&
                                [text containsString:game.gameFile.URLByDeletingLastPathComponent.path] &&
                                ![text containsString:@"제외할 메모"] && [NSFileManager.defaultManager fileExistsAtPath:copy.path];
                Check(@"요청문 내보내기", complete, error.localizedDescription ?: request.lastPathComponent);
                // 앱이 붙이는 문구도 깨지지 않아야 한다. 한글은 한국어 화면에서만 나오므로 언어를 고정해 실행한다.
                BOOL readable = [text hasPrefix:@"# HTML 게임 수정 요청\n"] && [text containsString:@"- 게임 폴더: `"] &&
                                [text containsString:@"## 메모 1\n"] && [text containsString:@"(0.02초)"] &&
                                [text containsString:@"**수정할 내용**"] && [text containsString:@"**유지할 것**"];
                Check(@"요청문의 한글 문구", readable, [text componentsSeparatedByString:@"\n"][0]);
                Check(@"복사할 글과 파일이 같음", [copied isEqual:text], @"");
                RunEncodingChecks(reopened);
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

#pragma mark - 여러 창

static void After(NSTimeInterval seconds, void (^block)(void)) {
    // 확인 창이 떠 있는 동안에도 실행되도록 common mode를 쓴다.
    NSTimer* timer = [NSTimer timerWithTimeInterval:seconds repeats:NO block:^(NSTimer*) { block(); }];
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
}

// 실제 입력처럼 앱의 이벤트 대기열에 마우스 클릭을 넣는다. point는 왼쪽 위가 원점이다.
static void Click(EditorWindowController* window, NSPoint point) {
    NSPoint location = NSMakePoint(point.x, window.window.contentView.bounds.size.height - point.y);
    NSEventType types[] = {NSEventTypeMouseMoved, NSEventTypeLeftMouseDown, NSEventTypeLeftMouseUp};
    for (int i = 0; i < 3; i++) {
        NSEventType type = types[i];
        After(0.1 * i, ^{
            [NSApp postEvent:[NSEvent mouseEventWithType:type
                                                location:location
                                           modifierFlags:0
                                               timestamp:NSProcessInfo.processInfo.systemUptime
                                            windowNumber:window.window.windowNumber
                                                 context:nil
                                             eventNumber:0
                                              clickCount:1
                                                pressure:1]
                     atStart:NO];
        });
    }
}

static const NSPoint kPlayButton = {80, 23};

static NSUInteger SavedMemoCount(NSURL* htmlFile, NSURL* directory) {
    return [[MemoStore alloc] initWithGameFile:htmlFile directory:directory].memos.count;
}

static void TypeMemo(EditorWindowController* window, NSString* text) {
    [window.game pickWholeScreen];
    NSTextView* field = (NSTextView*)window.window.firstResponder;
    if ([field isKindOfClass:NSTextView.class]) [field insertText:text replacementRange:NSMakeRange(NSNotFound, 0)];
}

// 창을 닫으려 하고, 뜨는 확인 창에서 index번째 버튼을 고른다.
static void CloseAnswering(EditorWindowController* window, NSInteger index, void (^done)(BOOL asked)) {
    __block BOOL asked = NO;
    After(0.5, ^{
        asked = NSApp.modalWindow != nil;
        if (asked) [NSApp stopModalWithCode:NSAlertFirstButtonReturn + index];
    });
    After(1, ^{ done(asked); });
    [window.window performClose:nil];
}

static void RunCloseChecks(id<EditorWindowOwner> app) {
    EditorWindowController* first = app.windows[0];
    TypeMemo(first, @"쓰던 메모");
    CloseAnswering(first, 0, ^(BOOL asked) {
        Check(@"작성 중이면 묻고, 계속 작성하면 창 유지", asked && first.window.visible && app.windows.count == 2, @"");
        __weak GameView* game = first.game;
        __weak WKWebView* webView = first.game.webView;
        __weak NSWindow* window = first.window;
        CloseAnswering(first, 1, ^(BOOL asked) {
            EditorWindowController* second = app.windows.lastObject;
            Check(@"버리면 그 창만 닫힘", asked && app.windows.count == 1 && second.window.visible, @"");
            NSInteger before = second.game.frame;
            After(1, ^{
                Check(@"남은 창은 계속 재생", second.game.playing && second.game.frame > before + 30,
                      [NSString stringWithFormat:@"%ld프레임", (long)(second.game.frame - before)]);
                Click(second, kPlayButton);
                After(0.6, ^{
                    Check(@"남은 창의 버튼 동작", !second.game.playing, @"");
                    // 위에서 first를 붙잡은 블록이 모두 끝난 뒤에 확인한다.
                    After(1, ^{
                        Check(@"닫은 창의 게임을 메모리에서 정리", !game && !webView && !window,
                              [NSString stringWithFormat:@"게임 %d, 웹뷰 %d, 창 %d", game != nil, webView != nil, window != nil]);
                        Finish();
                    });
                });
            });
        });
    });
}

static void RunWindowChecks(id<EditorWindowOwner> app, NSURL* directory) {
    NSURL* dodge = app.testGames[0];
    NSURL* targets = app.testGames[1];
    EditorWindowController* first = app.windows[0];
    [app openWindowWithGame:targets];
    EditorWindowController* second = app.windows.lastObject;
    // 서로 가리지 않게 화면을 반씩 나눈다. 좁은 창의 배치도 함께 확인한다.
    NSRect screen = first.window.screen.visibleFrame;
    CGFloat width = floor(screen.size.width / 2);
    [first.window setFrame:NSMakeRect(screen.origin.x, screen.origin.y, width, 640) display:YES];
    [second.window setFrame:NSMakeRect(screen.origin.x + width, screen.origin.y, width, 640) display:YES];
    first.window.level = second.window.level = NSFloatingWindowLevel;
    [first openGame:dodge];

    NSDate* deadline = [NSDate dateWithTimeIntervalSinceNow:kLoadTimeout];
    WaitUntilReady(first.game, deadline, ^{ WaitUntilReady(second.game, deadline, ^{ After(0.3, ^{
        printf("[여러 창]\n");
        Check(@"창마다 다른 게임", app.windows.count == 2 && [first.game.gameFile isEqual:dodge] && [second.game.gameFile isEqual:targets],
              [NSString stringWithFormat:@"%@, %@", first.window.title, second.window.title]);
        CGFloat gameWidth = second.game.view.frame.size.width;
        Check(@"화면 절반 폭에서 게임 목록 접기", second.window.frame.size.width <= width && second.game.view.frame.origin.x == 0 && gameWidth > 350,
              [NSString stringWithFormat:@"창 %.0f, 게임 %.0f", second.window.frame.size.width, gameWidth]);

        Click(second, kPlayButton);
        After(0.8, ^{
            Check(@"클릭한 창만 재생", second.game.playing && !first.game.playing && first.game.frame == 1,
                  [NSString stringWithFormat:@"%ld, %ld프레임", (long)first.game.frame, (long)second.game.frame]);
            Click(first, kPlayButton);
            After(0.8, ^{
                NSInteger a = first.game.frame, b = second.game.frame;
                NSDate* start = NSDate.date;
                After(2, ^{
                    double seconds = -start.timeIntervalSinceNow;
                    double fpsA = (first.game.frame - a) / seconds, fpsB = (second.game.frame - b) / seconds;
                    Check(@"두 게임 동시 재생", first.game.playing && second.game.playing && fpsA > 50 && fpsB > 50,
                          [NSString stringWithFormat:@"%.1f, %.1f fps", fpsA, fpsB]);
                    Click(first, kPlayButton);
                    After(0.6, ^{
                        Check(@"한 창만 정지", !first.game.playing && second.game.playing, @"");

                        TypeMemo(first, @"첫 번째 창의 메모");
                        After(1, ^{
                            [first.memos save];
                            Check(@"메모는 그 게임에만 저장", SavedMemoCount(dodge, directory) == 1 && SavedMemoCount(targets, directory) == 0, @"");

                            [second openGame:dodge];
                            Check(@"이미 열린 게임은 그 창을 앞으로", [second.game.gameFile isEqual:targets] && first.window.keyWindow, @"");
                            [app openWindowWithGame:targets];
                            Check(@"새 창으로 열어도 중복되지 않음", app.windows.count == 2 && second.window.keyWindow, @"");
                            RunCloseChecks(app);
                        });
                    });
                });
            });
        });
    }); }); });
}

// 언어마다 번역한 모든 글자가 글꼴에 있는지 확인한다. 빠진 번역은 빌드할 때 찾는다.
static void RunLanguageChecks() {
    for (const LanguageInfo& info : kLanguages) {
        ImFont* font = FontFor(info.language);
        NSMutableString* text = [NSMutableString stringWithUTF8String:info.name];
        if (info.column >= 0) {
            for (const auto& row : kTranslations) [text appendString:@(row[info.column])];
        }
        [text appendString:@"한글 é ñ ã ß Ж ゲーム 游戏 遊戲"]; // 메모에는 다른 언어도 섞어 쓸 수 있다
        NSMutableOrderedSet<NSString*>* missing = [NSMutableOrderedSet orderedSet];
        for (NSUInteger i = 0; i < text.length; i++) {
            unichar character = [text characterAtIndex:i];
            if (!font->IsGlyphInFont(character)) [missing addObject:[NSString stringWithCharacters:&character length:1]];
        }
        Check([@(info.name) stringByAppendingString:@" 글자 표시"], missing.count == 0,
              missing.count ? [missing.array componentsJoinedByString:@" "] : [NSString stringWithFormat:@"%lu자", text.length]);
    }
}

NSArray<NSString*>* SelfTestNames(void) {
    return @[ @"canvas-dodge", @"css-targets", @"module-catch", @"import-memo", @"languages", @"windows" ];
}

void RunSelfTest(id<EditorWindowOwner> app, NSURL* games, NSURL* memoDirectory, NSString* name) {
    GameView* game = app.windows[0].game;
    setvbuf(stdout, nullptr, _IOLBF, 0);
    if (![SelfTestNames() containsObject:name]) {
        Check(@"검증 이름", NO, name);
        Finish();
    }
    __weak GameView* weakGame = game; // 창을 닫는 검증에서 게임을 붙잡지 않게 한다
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kTotalTimeout * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        GameView* game = weakGame;
        BOOL visible = (game.webView.window.occlusionState & NSWindowOcclusionStateVisible) != 0;
        Check(@"시간 안에 완료", NO, [NSString stringWithFormat:@"%@, ready=%d, frame=%ld, 창 보임=%@",
              game.gameFile.URLByDeletingLastPathComponent.lastPathComponent, game.ready, (long)game.frame, visible ? @"예" : @"아니요"]);
        Finish();
    });

    if ([name isEqual:@"languages"]) {
        RunLanguageChecks();
        Finish();
    }
    if ([name isEqual:@"windows"]) return RunWindowChecks(app, memoDirectory);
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

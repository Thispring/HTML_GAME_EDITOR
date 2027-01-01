#import "SelfTest.h"

static const NSTimeInterval kLoadTimeout = 10;
static const NSTimeInterval kTotalTimeout = 50;

static void Finish(int code) {
    fflush(stdout);
    exit(code);
}

static void WaitUntilReady(GameView* game, NSDate* deadline, void (^done)(void)) {
    if (game.ready) return done();
    if (deadline.timeIntervalSinceNow < 0) {
        printf("FAIL 로딩 시간 초과: %s\n", game.lastError.UTF8String ?: "원인 불명");
        Finish(1);
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        WaitUntilReady(game, deadline, done);
    });
}

static void RunNext(GameView* game, NSURL* games, NSString* script, NSArray<NSArray<NSString*>*>* runs,
                    NSUInteger index, NSMutableDictionary* finals, int failures) {
    if (index == runs.count) {
        printf("%s (실패 %d개)\n", failures ? "FAILED" : "PASSED", failures);
        Finish(failures ? 1 : 0);
    }
    NSString* name = runs[index][0];
    NSString* mode = runs[index][1];
    [game loadGame:[games URLByAppendingPathComponent:[name stringByAppendingString:@"/index.html"]]];
    WaitUntilReady(game, [NSDate dateWithTimeIntervalSinceNow:kLoadTimeout], ^{
        [game.webView callAsyncJavaScript:script
                                arguments:@{@"game" : name, @"mode" : mode}
                                  inFrame:nil
                           inContentWorld:WKContentWorld.pageWorld
                        completionHandler:^(id result, NSError* error) {
            int failed = failures;
            printf("[%s / %s]\n", name.UTF8String, mode.UTF8String);
            if (error) {
                printf("  FAIL 스크립트 오류: %s\n", error.userInfo.description.UTF8String);
                failed++;
            }
            for (NSDictionary* check in result[@"checks"]) {
                BOOL ok = [check[@"ok"] boolValue];
                printf("  %s %s: %s\n", ok ? "ok  " : "FAIL", [check[@"name"] UTF8String],
                       [check[@"detail"] UTF8String]);
                if (!ok) failed++;
            }
            if (game.lastError) {
                printf("  FAIL 게임 오류: %s\n", game.lastError.UTF8String);
                failed++;
            }
            // 같은 게임을 두 번 재실행한 최종 상태는 같아야 한다.
            NSString* final = result[@"final"];
            if (final) {
                if (finals[name]) {
                    BOOL same = [finals[name] isEqual:final];
                    printf("  %s 재실행 결과 일치: %s\n", same ? "ok  " : "FAIL", final.UTF8String);
                    if (!same) failed++;
                }
                finals[name] = final;
            }
            RunNext(game, games, script, runs, index + 1, finals, failed);
        }];
    });
}

void RunSelfTest(GameView* game, NSURL* games, NSArray<NSString*>* names) {
    setvbuf(stdout, nullptr, _IOLBF, 0);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kTotalTimeout * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        BOOL visible = (game.webView.window.occlusionState & NSWindowOcclusionStateVisible) != 0;
        printf("FAIL 시간 초과: %s, ready=%d, frame=%ld, 창 보임=%s\n",
               game.gameURL.URLByDeletingLastPathComponent.lastPathComponent.UTF8String, game.ready,
               (long)game.frame, visible ? "예" : "아니요");
        Finish(1);
    });
    NSURL* url = [NSBundle.mainBundle URLForResource:@"selftest" withExtension:@"js" subdirectory:@"Tests"];
    NSString* script = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:nil];
    if (!script) {
        printf("FAIL selftest.js를 읽을 수 없습니다\n");
        Finish(1);
    }
    NSMutableArray* runs = [NSMutableArray array];
    for (NSString* name in names) {
        [runs addObjectsFromArray:@[ @[ name, @"checks" ], @[ name, @"replay" ], @[ name, @"replay" ] ]];
    }
    RunNext(game, games, script, runs, 0, [NSMutableDictionary dictionary], 0);
}

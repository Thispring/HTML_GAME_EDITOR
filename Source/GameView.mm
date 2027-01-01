#import "GameView.h"
#import "Language.h"

@interface GameView () <WKScriptMessageHandler, WKNavigationDelegate>
@end

@implementation GameView {
    NSString* _lastError;
    BOOL _crashed;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;

    NSURL* scriptURL = [NSBundle.mainBundle URLForResource:@"time_control" withExtension:@"js"];
    NSError* error = nil;
    NSString* source = [NSString stringWithContentsOfURL:scriptURL encoding:NSUTF8StringEncoding error:&error];
    if (!source) {
        [NSException raise:NSInternalInconsistencyException format:@"time_control.js를 읽을 수 없습니다: %@", error];
    }

    WKWebViewConfiguration* config = [[WKWebViewConfiguration alloc] init];
    config.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
    [config.userContentController addScriptMessageHandler:self name:@"editor"];
    [config.userContentController
        addUserScript:[[WKUserScript alloc] initWithSource:source
                                             injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                          forMainFrameOnly:YES]];

    _webView = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:config];
    _webView.navigationDelegate = self;
    if (@available(macOS 13.3, *)) _webView.inspectable = YES;
    return self;
}

- (void)loadGame:(NSURL*)indexURL {
    _gameURL = indexURL;
    [self resetState];
    [_webView loadFileURL:indexURL allowingReadAccessToURL:indexURL.URLByDeletingLastPathComponent];
}

- (void)reload {
    if (_gameURL) [self loadGame:_gameURL];
}

- (void)play {
    [self run:@"__editorClock.play()"];
    // 방향키 등이 바로 게임으로 들어가게 한다.
    [_webView.window makeFirstResponder:_webView];
}

- (void)pause {
    [self run:@"__editorClock.pause()"];
}

- (void)step {
    [self run:@"void __editorClock.step()"];
}

- (void)run:(NSString*)script {
    if (_ready) [_webView evaluateJavaScript:script completionHandler:nil];
}

- (void)resetState {
    _ready = NO;
    _playing = NO;
    _frame = 0;
    _timeMs = 0;
    _lastError = nil;
    _crashed = NO;
}

- (NSString*)lastError {
    if (!_crashed) return _lastError;
    return @(Tr("게임 프로세스가 종료되었습니다. 다시 불러오세요.", "The game process ended. Please reload the game."));
}

#pragma mark - WKScriptMessageHandler

- (void)userContentController:(WKUserContentController*)controller
      didReceiveScriptMessage:(WKScriptMessage*)message {
    if (![message.body isKindOfClass:NSDictionary.class]) return;
    NSDictionary* body = message.body;
    NSString* type = body[@"type"];
    if ([type isEqual:@"state"]) {
        _frame = [body[@"frame"] integerValue];
        _timeMs = [body[@"time"] doubleValue];
        _playing = [body[@"playing"] boolValue];
    } else if ([type isEqual:@"ready"]) {
        _ready = YES;
    } else if ([type isEqual:@"error"]) {
        _lastError = [body[@"message"] description];
    }
}

#pragma mark - WKNavigationDelegate

- (void)webView:(WKWebView*)webView
    didFailProvisionalNavigation:(WKNavigation*)navigation
                       withError:(NSError*)error {
    // 다른 게임을 바로 이어서 열면 이전 로딩이 취소되는데, 이는 오류가 아니다.
    if (error.code != NSURLErrorCancelled) _lastError = error.localizedDescription;
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView*)webView {
    [self resetState];
    _crashed = YES;
}

@end

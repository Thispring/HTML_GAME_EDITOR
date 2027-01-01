#import "GameView.h"
#import "Language.h"
#import "LocalServer.h"

@implementation GamePick
@end

// 고른 대상은 점선 사각형, 클릭한 위치는 빨간 원으로 그린다. 왼쪽 위가 원점인 좌표를 쓴다.
static void DrawMarker(GamePick* pick) {
    if (!pick.hasPosition) return;
    NSArray<NSNumber*>* rect = pick.target[@"rect"];
    NSString* tag = pick.target[@"tag"];
    BOOL fillsScreen = [@[ @"canvas", @"body", @"html" ] containsObject:tag ?: @"html"];
    [NSColor.systemRedColor setStroke];
    if (rect.count == 4 && !fillsScreen) {
        NSBezierPath* outline = [NSBezierPath bezierPathWithRect:
            NSMakeRect(rect[0].doubleValue, rect[1].doubleValue, rect[2].doubleValue, rect[3].doubleValue)];
        const CGFloat dash[] = {5, 3};
        [outline setLineDash:dash count:2 phase:0];
        outline.lineWidth = 1.5;
        [outline stroke];
    }
    NSBezierPath* ring = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(pick.position.x - 12, pick.position.y - 12, 24, 24)];
    ring.lineWidth = 3;
    [ring stroke];
}

// 웹뷰 위에 선택 표시만 그리고, 클릭은 그대로 게임으로 통과시킨다.
@interface MarkerView : NSView
@property(nonatomic) GamePick* pick;
@end

@implementation MarkerView
- (BOOL)isFlipped {
    return YES;
}
- (NSView*)hitTest:(NSPoint)point {
    return nil;
}
- (void)setPick:(GamePick*)pick {
    _pick = pick;
    self.needsDisplay = YES;
}
- (void)drawRect:(NSRect)dirtyRect {
    if (_pick) DrawMarker(_pick);
}
@end

@interface GameView () <WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate>
@end

@implementation GameView {
    LocalServer* _server;
    NSURL* _pageURL;
    MarkerView* _marker;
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
    // 서버 포트가 매번 달라 이전 저장 데이터를 다시 쓸 수 없으므로 디스크에 쌓지 않는다.
    config.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
    [config.userContentController addScriptMessageHandler:self name:@"editor"];
    [config.userContentController
        addUserScript:[[WKUserScript alloc] initWithSource:source
                                             injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                          forMainFrameOnly:YES]];

    _view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 640, 480)];
    _webView = [[WKWebView alloc] initWithFrame:_view.bounds configuration:config];
    _webView.navigationDelegate = self;
    _webView.UIDelegate = self;
    if (@available(macOS 13.3, *)) _webView.inspectable = YES;
    _marker = [[MarkerView alloc] initWithFrame:_view.bounds];
    for (NSView* view in @[ _webView, _marker ]) {
        view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [_view addSubview:view];
    }
    return self;
}

- (void)loadGame:(NSURL*)htmlFile {
    _gameFile = htmlFile;
    _pageURL = nil;
    [self resetState];
    [_webView stopLoading];
    [_server stop];

    LocalServer* server = [[LocalServer alloc] initWithRoot:htmlFile.URLByDeletingLastPathComponent];
    _server = server;
    [server startWithCompletion:^(NSURL* baseURL) {
        if (server != self->_server) return; // 그사이 다른 게임을 열었다
        if (!baseURL) {
            self->_lastError = @(Tr("로컬 서버를 시작하지 못했습니다.", "Could not start the local server."));
            return;
        }
        self->_pageURL = [baseURL URLByAppendingPathComponent:htmlFile.lastPathComponent];
        [self reload];
    }];
}

- (void)reload {
    if (!_pageURL) return;
    [self resetState];
    [_webView loadRequest:[NSURLRequest requestWithURL:_pageURL]];
}

- (void)close {
    _onPick = nil;
    [_webView stopLoading];
    // 웹뷰가 이 객체를 붙잡고 있어, 끊지 않으면 창을 닫아도 게임이 계속 돌아간다.
    [_webView.configuration.userContentController removeScriptMessageHandlerForName:@"editor"];
    [_webView removeFromSuperview];
    [_server stop];
    _server = nil;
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
    [self clearMarker];
}

- (NSString*)lastError {
    if (!_crashed) return _lastError;
    return @(Tr("게임 프로세스가 종료되었습니다. 다시 불러오세요.", "The game process ended. Please reload the game."));
}

#pragma mark - 대상 선택

- (void)pickWholeScreen {
    if (!_ready || _playing) return;
    GamePick* pick = [[GamePick alloc] init];
    pick.frame = _frame;
    pick.timeMs = _timeMs;
    pick.viewport = _webView.bounds.size;
    [self didPick:pick];
}

- (void)didPick:(GamePick*)pick {
    _marker.pick = pick;
    void (^handler)(GamePick*) = _onPick; // 처리 중에 onPick이 바뀌어도 안전하게 붙잡아 둔다
    if (handler) handler(pick);
}

- (void)clearMarker {
    _marker.pick = nil;
}

- (void)captureForPick:(GamePick*)pick completion:(void (^)(NSData*))completion {
    [_webView takeSnapshotWithConfiguration:nil completionHandler:^(NSImage* image, NSError*) {
        if (!image) return completion(nil);
        CGImageRef source = [image CGImageForProposedRect:nil context:nil hints:nil];
        NSInteger width = CGImageGetWidth(source), height = CGImageGetHeight(source);
        NSBitmapImageRep* bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:nil
                                                                           pixelsWide:width
                                                                           pixelsHigh:height
                                                                        bitsPerSample:8
                                                                      samplesPerPixel:4
                                                                             hasAlpha:YES
                                                                             isPlanar:NO
                                                                       colorSpaceName:NSDeviceRGBColorSpace
                                                                          bytesPerRow:0
                                                                         bitsPerPixel:0];
        NSGraphicsContext* context = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
        if (!context) return completion(nil);
        CGContextDrawImage(context.CGContext, CGRectMake(0, 0, width, height), source);
        // 이후로는 화면과 같은 단위, 왼쪽 위 원점으로 그린다.
        CGContextTranslateCTM(context.CGContext, 0, height);
        CGContextScaleCTM(context.CGContext, width / image.size.width, -height / image.size.height);
        [NSGraphicsContext saveGraphicsState];
        NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:context.CGContext flipped:YES];
        DrawMarker(pick);
        [NSGraphicsContext restoreGraphicsState];
        completion([bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}]);
    }];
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
        if (_playing || _frame != _marker.pick.frame) [self clearMarker];
    } else if ([type isEqual:@"ready"]) {
        _ready = YES;
    } else if ([type isEqual:@"error"]) {
        _lastError = [body[@"message"] description];
    } else if ([type isEqual:@"pick"] && _ready) {
        GamePick* pick = [[GamePick alloc] init];
        pick.frame = [body[@"frame"] integerValue];
        pick.timeMs = [body[@"time"] doubleValue];
        pick.viewport = NSMakeSize([body[@"width"] doubleValue], [body[@"height"] doubleValue]);
        pick.hasPosition = YES;
        pick.position = NSMakePoint([body[@"x"] doubleValue], [body[@"y"] doubleValue]);
        NSDictionary* target = body[@"target"];
        if ([target isKindOfClass:NSDictionary.class] && [NSJSONSerialization isValidJSONObject:target]) pick.target = target;
        [self didPick:pick];
    }
}

#pragma mark - WKNavigationDelegate

- (void)webView:(WKWebView*)webView
    decidePolicyForNavigationAction:(WKNavigationAction*)action
                    decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    NSURL* url = action.request.URL;
    BOOL isGame = [url.host isEqual:_pageURL.host] && [url.port isEqual:_pageURL.port];
    // 게임이 외부 사이트로 이동하면 에디터의 시간 제어가 그 사이트에 적용되므로 막는다.
    if (action.targetFrame.isMainFrame && !isGame && ![url.scheme isEqual:@"about"]) {
        _lastError = [NSString stringWithFormat:@(Tr("외부 페이지로 이동하지 않았습니다: %@", "Blocked navigation to an external page: %@")),
                                                url.absoluteString];
        return decisionHandler(WKNavigationActionPolicyCancel);
    }
    decisionHandler(WKNavigationActionPolicyAllow);
}

- (void)webView:(WKWebView*)webView
    didFailProvisionalNavigation:(WKNavigation*)navigation
                       withError:(NSError*)error {
    // 다른 게임을 바로 이어서 열면 이전 로딩이 취소되는데, 이는 오류가 아니다.
    BOOL interrupted = error.code == NSURLErrorCancelled || [error.domain isEqual:@"WebKitErrorDomain"];
    if (!interrupted) _lastError = error.localizedDescription;
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView*)webView {
    [self resetState];
    _crashed = YES;
}

#pragma mark - WKUIDelegate

// 웹뷰는 alert 등을 직접 보여주지 않으므로 앱이 대신 띄운다.
- (NSAlert*)dialogWithMessage:(NSString*)message cancellable:(BOOL)cancellable {
    NSAlert* alert = [[NSAlert alloc] init];
    alert.messageText = _gameFile.URLByDeletingLastPathComponent.lastPathComponent;
    alert.informativeText = message;
    [alert addButtonWithTitle:@(Tr("확인", "OK"))];
    if (cancellable) [alert addButtonWithTitle:@(Tr("취소", "Cancel"))];
    return alert;
}

- (void)webView:(WKWebView*)webView
    runJavaScriptAlertPanelWithMessage:(NSString*)message
                      initiatedByFrame:(WKFrameInfo*)frame
                     completionHandler:(void (^)(void))completionHandler {
    [[self dialogWithMessage:message cancellable:NO] runModal];
    completionHandler();
}

- (void)webView:(WKWebView*)webView
    runJavaScriptConfirmPanelWithMessage:(NSString*)message
                        initiatedByFrame:(WKFrameInfo*)frame
                       completionHandler:(void (^)(BOOL))completionHandler {
    completionHandler([[self dialogWithMessage:message cancellable:YES] runModal] == NSAlertFirstButtonReturn);
}

- (void)webView:(WKWebView*)webView
    runJavaScriptTextInputPanelWithPrompt:(NSString*)prompt
                              defaultText:(NSString*)defaultText
                         initiatedByFrame:(WKFrameInfo*)frame
                        completionHandler:(void (^)(NSString*))completionHandler {
    NSAlert* alert = [self dialogWithMessage:prompt cancellable:YES];
    NSTextField* field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 260, 24)];
    field.stringValue = defaultText ?: @"";
    alert.accessoryView = field;
    completionHandler([alert runModal] == NSAlertFirstButtonReturn ? field.stringValue : nil);
}

@end

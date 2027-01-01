#import <Cocoa/Cocoa.h>

#import "EditorWindow.h"
#import "Language.h"
#import "SelfTest.h"

static NSString* const kRecentGamesKey = @"recentGames";
static const NSUInteger kMaxRecentGames = 8;

@interface AppDelegate : NSObject <NSApplicationDelegate, EditorWindowOwner>
@end

@implementation AppDelegate {
    id<MTLDevice> _device;
    NSURL* _memoDirectory;
    NSMutableArray<EditorWindowController*>* _windows;
}

@synthesize testGames = _testGames;
@synthesize recentGames = _recentGames;

- (void)applicationDidFinishLaunching:(NSNotification*)notification {
    _device = MTLCreateSystemDefaultDevice();
    if (!_device) {
        fprintf(stderr, "%s\n", Tr("Metal을 지원하지 않는 Mac입니다.", "This Mac does not support Metal."));
        exit(1);
    }
    _windows = [NSMutableArray array];
    NSURL* games = [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"TestGames"];
    NSMutableArray* testGames = [NSMutableArray array];
    for (NSString* name in [[NSFileManager.defaultManager contentsOfDirectoryAtPath:games.path error:nil]
             sortedArrayUsingSelector:@selector(compare:)]) {
        [testGames addObject:[games URLByAppendingPathComponent:[name stringByAppendingString:@"/index.html"]]];
    }
    _testGames = testGames;
    [self buildMenu];

    NSArray<NSString*>* arguments = NSProcessInfo.processInfo.arguments;
    NSUInteger selfTest = [arguments indexOfObject:@"--selftest"];
    if (selfTest != NSNotFound && selfTest + 1 < arguments.count) {
        [self startSelfTest:arguments[selfTest + 1] games:games];
        return;
    }

    _memoDirectory = MemoStore.defaultDirectory;
    NSMutableArray* recent = [NSMutableArray array];
    for (NSString* path in [NSUserDefaults.standardUserDefaults stringArrayForKey:kRecentGamesKey]) {
        if ([NSFileManager.defaultManager fileExistsAtPath:path]) [recent addObject:[NSURL fileURLWithPath:path]];
    }
    _recentGames = recent;
    [self openWindowWithGame:_recentGames.firstObject ?: _testGames.firstObject];
    [NSApp activateIgnoringOtherApps:YES];
}

- (void)startSelfTest:(NSString*)name games:(NSURL*)games {
    _memoDirectory = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
    [self openWindowWithGame:nil];
    [NSApp activateIgnoringOtherApps:YES];
    // 창이 완전히 가려지면 macOS가 웹뷰의 화면 갱신을 멈춘다.
    // 검증 중에는 창을 항상 위에 두고, 동시에 실행되는 창끼리도 가리지 않게 어긋나게 둔다.
    NSWindow* window = _windows[0].window;
    [window setContentSize:NSMakeSize(1240, 600)];
    window.level = NSFloatingWindowLevel;
    NSUInteger index = [SelfTestNames() indexOfObject:name];
    CGFloat offset = index == NSNotFound ? 0 : 60.0 * index;
    NSPoint origin = window.frame.origin;
    [window setFrameOrigin:NSMakePoint(origin.x + offset, origin.y - offset)];
    [_windows[0] layoutGameView];
    RunSelfTest(self, games, _memoDirectory, name);
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication*)sender {
    return YES;
}

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication*)sender {
    for (EditorWindowController* window in [_windows copy]) {
        if (window.memos.hasUnsavedDraft) [window.window makeKeyAndOrderFront:nil]; // 어느 창의 메모인지 보이게 한다
        if (![window.memos confirmDiscard]) return NSTerminateCancel;
    }
    return NSTerminateNow;
}

#pragma mark - EditorWindowOwner

- (NSArray<EditorWindowController*>*)windows {
    return [_windows copy];
}

- (void)openWindowWithGame:(NSURL*)htmlFile {
    if (htmlFile && [self showWindowWithGame:htmlFile except:nil]) return;
    NSWindow* front = NSApp.mainWindow ?: _windows.lastObject.window;
    EditorWindowController* window = [[EditorWindowController alloc] initWithOwner:self device:_device memoDirectory:_memoDirectory];
    [_windows addObject:window];
    if (front) {
        // 앞 창과 같은 크기로, 조금 어긋나게 둔다.
        [window.window setFrame:front.frame display:NO];
        [window.window cascadeTopLeftFromPoint:[front cascadeTopLeftFromPoint:NSZeroPoint]];
    } else {
        [window.window center];
    }
    [window.window makeKeyAndOrderFront:nil];
    if (htmlFile) [window openGame:htmlFile];
}

- (BOOL)showWindowWithGame:(NSURL*)htmlFile except:(EditorWindowController*)except {
    NSString* folder = htmlFile.URLByDeletingLastPathComponent.URLByResolvingSymlinksInPath.path;
    for (EditorWindowController* window in _windows) {
        NSURL* open = window.game.gameFile;
        if (window == except || ![open.URLByDeletingLastPathComponent.URLByResolvingSymlinksInPath.path isEqual:folder]) continue;
        [window.window makeKeyAndOrderFront:nil];
        // 같은 폴더의 다른 HTML 파일을 골랐다면 그 창에서 바꿔 연다.
        if (![open isEqual:htmlFile]) [window openGame:htmlFile];
        return YES;
    }
    return NO;
}

- (void)addRecentGame:(NSURL*)htmlFile {
    NSMutableArray<NSURL*>* recent = [_recentGames mutableCopy];
    [recent removeObject:htmlFile];
    [recent insertObject:htmlFile atIndex:0];
    if (recent.count > kMaxRecentGames) [recent removeLastObject];
    _recentGames = recent;
    [NSUserDefaults.standardUserDefaults setObject:[recent valueForKey:@"path"] forKey:kRecentGamesKey];
}

- (void)windowDidClose:(EditorWindowController*)window {
    [_windows removeObject:window];
    // 닫은 창의 ImGui 상태는 사라졌으므로 남은 창의 것으로 바꿔 둔다.
    [_windows.firstObject makeCurrent];
}

- (void)languageDidChange {
    [self buildMenu];
}

#pragma mark - 메뉴

- (void)newWindow:(id)sender {
    [self openWindowWithGame:nil];
}

// 대상을 정하지 않은 항목은 맨 앞 창(EditorWindowController)이 받고, 창이 받지 않으면 앱이 받는다.
- (void)buildMenu {
    NSMenu* bar = [[NSMenu alloc] init];
    NSMenu* app = [[NSMenu alloc] init];
    [app addItemWithTitle:@(Tr("HTML Game Editor 종료", "Quit HTML Game Editor")) action:@selector(terminate:) keyEquivalent:@"q"];
    NSMenu* run = [[NSMenu alloc] initWithTitle:@(Tr("실행", "Run"))];
    [run addItemWithTitle:@(Tr("재생/정지", "Play/Pause")) action:@selector(togglePlay:) keyEquivalent:@"p"];
    [run addItemWithTitle:@(Tr("한 프레임 진행", "Next Frame")) action:@selector(stepFrame:) keyEquivalent:@"]"];
    [run addItemWithTitle:@(Tr("처음부터", "Restart")) action:@selector(restart:) keyEquivalent:@"r"];
    NSMenu* file = [[NSMenu alloc] initWithTitle:@(Tr("파일", "File"))];
    [file addItemWithTitle:@(Tr("새 창", "New Window")) action:@selector(newWindow:) keyEquivalent:@"n"];
    [file addItemWithTitle:@(Tr("게임 불러오기…", "Import Game…")) action:@selector(importGame:) keyEquivalent:@"o"];
    [file addItemWithTitle:@(Tr("메모 저장", "Save Memo")) action:@selector(saveMemo:) keyEquivalent:@"s"];
    [file addItemWithTitle:@(Tr("창 닫기", "Close Window")) action:@selector(performClose:) keyEquivalent:@"w"];
    // 메모 입력창에서 복사, 붙여넣기 단축키를 쓰려면 메뉴가 있어야 한다.
    NSMenu* edit = [[NSMenu alloc] initWithTitle:@(Tr("편집", "Edit"))];
    [edit addItemWithTitle:@(Tr("실행 취소", "Undo")) action:@selector(undo:) keyEquivalent:@"z"];
    [edit addItemWithTitle:@(Tr("다시 실행", "Redo")) action:@selector(redo:) keyEquivalent:@"Z"];
    [edit addItemWithTitle:@(Tr("오려두기", "Cut")) action:@selector(cut:) keyEquivalent:@"x"];
    [edit addItemWithTitle:@(Tr("복사", "Copy")) action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:@(Tr("붙여넣기", "Paste")) action:@selector(paste:) keyEquivalent:@"v"];
    [edit addItemWithTitle:@(Tr("전체 선택", "Select All")) action:@selector(selectAll:) keyEquivalent:@"a"];
    NSMenu* view = [[NSMenu alloc] initWithTitle:@(Tr("보기", "View"))];
    NSMenuItem* sidebar = [view addItemWithTitle:@(Tr("게임 목록 보기/숨기기", "Show/Hide Game List"))
                                          action:@selector(toggleSidebarVisible:)
                                   keyEquivalent:@"s"];
    sidebar.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagControl;
    NSMenu* window = [[NSMenu alloc] initWithTitle:@(Tr("윈도우", "Window"))];
    [window addItemWithTitle:@(Tr("최소화", "Minimize")) action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    [window addItemWithTitle:@(Tr("확대/축소", "Zoom")) action:@selector(performZoom:) keyEquivalent:@""];
    for (NSMenu* menu in @[ app, file, edit, view, run, window ]) {
        NSMenuItem* item = [[NSMenuItem alloc] init];
        item.submenu = menu;
        [bar addItem:item];
    }
    NSApp.mainMenu = bar;
    NSApp.windowsMenu = window; // macOS가 열린 창 목록과 창 배치 항목을 넣는다
}

@end

int main() {
    @autoreleasepool {
        NSApplication* app = [EditorApplication sharedApplication];
        app.activationPolicy = NSApplicationActivationPolicyRegular;
        AppDelegate* delegate = [[AppDelegate alloc] init];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}

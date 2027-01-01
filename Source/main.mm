#import <Cocoa/Cocoa.h>
#import <MetalKit/MetalKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#import "GameView.h"
#import "Language.h"
#import "MemoPanel.h"
#import "SelfTest.h"
#include "imgui.h"
#include "imgui_impl_metal.h"
#include "imgui_impl_osx.h"

static const float kToolbarHeight = 48.0f;
static const float kSidebarWidth = 240.0f;
static const float kMemoPanelWidth = 320.0f;
static const float kLanguageButtonWidth = 84.0f;
static NSString* const kRecentGamesKey = @"recentGames";
static const NSUInteger kMaxRecentGames = 8;

// 게임이 preventDefault()를 부르지 않은 키는 WebKit이 창으로 되돌려 보내고, 창은 기본적으로 경고음을 낸다.
@interface EditorWindow : NSWindow
@end

@implementation EditorWindow
- (void)keyDown:(NSEvent*)event {
    // 게임이나 입력창이 쓰지 않은 키는 경고음 없이 무시한다.
}
@end

@interface AppDelegate : NSObject <NSApplicationDelegate, MTKViewDelegate>
@end

@implementation AppDelegate {
    NSWindow* _window;
    MTKView* _metalView;
    id<MTLCommandQueue> _queue;
    GameView* _game;
    MemoPanel* _memos;
    NSURL* _gamesDirectory;
    NSArray<NSURL*>* _testGames;   // 시작 HTML 파일
    NSArray<NSURL*>* _recentGames; // 최근에 연 순서
    NSString* _importError;
}

- (void)applicationDidFinishLaunching:(NSNotification*)notification {
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    if (!device) {
        fprintf(stderr, "%s\n", Tr("Metal을 지원하지 않는 Mac입니다.", "This Mac does not support Metal."));
        exit(1);
    }
    _queue = [device newCommandQueue];

    NSRect frame = NSMakeRect(0, 0, 1400, 760);
    _window = [[EditorWindow alloc] initWithContentRect:frame
                                          styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                    NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                                            backing:NSBackingStoreBuffered
                                              defer:NO];
    _window.releasedWhenClosed = NO;
    _window.title = @"HTML Game Editor";
    _window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    _window.contentMinSize = NSMakeSize(960, 600);

    _metalView = [[MTKView alloc] initWithFrame:frame device:device];
    _metalView.clearColor = MTLClearColorMake(0.07, 0.07, 0.08, 1);
    _metalView.delegate = self;
    _window.contentView = _metalView;

    IMGUI_CHECKVERSION();
    ImGui::CreateContext();
    ImGui::StyleColorsDark();
    ImGuiIO& io = ImGui::GetIO();
    io.IniFilename = nullptr;
    // 기본 글꼴에는 한글이 없어 macOS 한글 글꼴을 쓴다.
    const char* font = "/System/Library/Fonts/AppleSDGothicNeo.ttc";
    if (![NSFileManager.defaultManager fileExistsAtPath:@(font)] || !io.Fonts->AddFontFromFileTTF(font, 16.0f)) {
        io.Fonts->AddFontDefault();
    }
    ImGui_ImplMetal_Init(device);
    ImGui_ImplOSX_Init(_metalView);

    _game = [[GameView alloc] init];
    [_metalView addSubview:_game.view];
    _gamesDirectory = [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"TestGames"];

    NSArray<NSString*>* arguments = NSProcessInfo.processInfo.arguments;
    NSUInteger selfTest = [arguments indexOfObject:@"--selftest"];
    if (selfTest != NSNotFound && selfTest + 1 < arguments.count) {
        [self startSelfTest:arguments[selfTest + 1]];
        return;
    }

    _memos = [[MemoPanel alloc] initWithHost:_metalView game:_game directory:MemoStore.defaultDirectory];
    NSMutableArray* testGames = [NSMutableArray array];
    for (NSString* name in [[NSFileManager.defaultManager contentsOfDirectoryAtPath:_gamesDirectory.path error:nil]
             sortedArrayUsingSelector:@selector(compare:)]) {
        [testGames addObject:[_gamesDirectory URLByAppendingPathComponent:[name stringByAppendingString:@"/index.html"]]];
    }
    _testGames = testGames;
    NSMutableArray* recent = [NSMutableArray array];
    for (NSString* path in [NSUserDefaults.standardUserDefaults stringArrayForKey:kRecentGamesKey]) {
        if ([NSFileManager.defaultManager fileExistsAtPath:path]) [recent addObject:[NSURL fileURLWithPath:path]];
    }
    _recentGames = recent;

    [self buildMenu];
    [self showWindow];
    NSURL* first = _recentGames.firstObject ?: _testGames.firstObject;
    if (first) [self openGame:first];
}

- (void)showWindow {
    [_window center];
    [_window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (void)startSelfTest:(NSString*)name {
    // 창이 완전히 가려지면 macOS가 웹뷰의 화면 갱신을 멈춘다.
    // 검증 중에는 창을 항상 위에 두고, 동시에 실행되는 창끼리도 가리지 않게 어긋나게 둔다.
    [_window setContentSize:NSMakeSize(1240, 600)];
    [self showWindow];
    _window.level = NSFloatingWindowLevel;
    NSUInteger index = [SelfTestNames() indexOfObject:name];
    CGFloat offset = index == NSNotFound ? 0 : 60.0 * index;
    NSPoint origin = _window.frame.origin;
    [_window setFrameOrigin:NSMakePoint(origin.x + offset, origin.y - offset)];
    [self layoutGameView];
    RunSelfTest(_game, _gamesDirectory, name);
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication*)sender {
    return YES;
}

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication*)sender {
    return !_memos || [_memos confirmDiscard] ? NSTerminateNow : NSTerminateCancel;
}

#pragma mark - 게임 열기

- (void)openGame:(NSURL*)htmlFile {
    if (![htmlFile isEqual:_game.gameFile]) {
        if (![_memos confirmDiscard]) return;
        [_memos openGameFile:htmlFile];
    }
    _importError = nil;
    [_game loadGame:htmlFile];
}

- (void)importGame:(id)sender {
    NSOpenPanel* panel = [NSOpenPanel openPanel];
    panel.canChooseDirectories = YES;
    panel.canChooseFiles = YES;
    panel.allowedContentTypes = @[ UTTypeHTML ];
    panel.message = @(Tr("게임 폴더나 시작 HTML 파일을 고르세요.", "Choose a game folder or its starting HTML file."));
    panel.prompt = @(Tr("불러오기", "Import"));
    if ([panel runModal] != NSModalResponseOK) return;

    NSURL* file = panel.URL;
    NSNumber* isDirectory = nil;
    [file getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:nil];
    if (isDirectory.boolValue) file = [file URLByAppendingPathComponent:@"index.html"];
    if (![NSFileManager.defaultManager fileExistsAtPath:file.path]) {
        _importError = [NSString stringWithFormat:@(Tr("%@ 폴더에 index.html이 없습니다. 시작 HTML 파일을 직접 골라 주세요.",
                                                       "No index.html in %@. Choose the starting HTML file instead.")),
                                                  panel.URL.lastPathComponent];
        return;
    }
    [self openGame:file];
    if (![file isEqual:_game.gameFile]) return; // 작성 중인 메모 때문에 취소했다

    NSMutableArray<NSURL*>* recent = [_recentGames mutableCopy];
    [recent removeObject:file];
    [recent insertObject:file atIndex:0];
    if (recent.count > kMaxRecentGames) [recent removeLastObject];
    _recentGames = recent;
    [NSUserDefaults.standardUserDefaults setObject:[recent valueForKey:@"path"] forKey:kRecentGamesKey];
}

#pragma mark - 메뉴

- (void)buildMenu {
    NSMenu* bar = [[NSMenu alloc] init];
    NSMenu* app = [[NSMenu alloc] init];
    [app addItemWithTitle:@(Tr("HTML Game Editor 종료", "Quit HTML Game Editor")) action:@selector(terminate:) keyEquivalent:@"q"];
    NSMenu* run = [[NSMenu alloc] initWithTitle:@(Tr("실행", "Run"))];
    [run addItemWithTitle:@(Tr("재생/정지", "Play/Pause")) action:@selector(togglePlay:) keyEquivalent:@"p"];
    [run addItemWithTitle:@(Tr("한 프레임 진행", "Next Frame")) action:@selector(stepFrame:) keyEquivalent:@"]"];
    [run addItemWithTitle:@(Tr("처음부터", "Restart")) action:@selector(restart:) keyEquivalent:@"r"];
    NSMenu* file = [[NSMenu alloc] initWithTitle:@(Tr("파일", "File"))];
    [file addItemWithTitle:@(Tr("게임 불러오기…", "Import Game…")) action:@selector(importGame:) keyEquivalent:@"o"];
    [file addItemWithTitle:@(Tr("메모 저장", "Save Memo")) action:@selector(saveMemo:) keyEquivalent:@"s"];
    // 메모 입력창에서 복사, 붙여넣기 단축키를 쓰려면 메뉴가 있어야 한다.
    NSMenu* edit = [[NSMenu alloc] initWithTitle:@(Tr("편집", "Edit"))];
    [edit addItemWithTitle:@(Tr("실행 취소", "Undo")) action:@selector(undo:) keyEquivalent:@"z"];
    [edit addItemWithTitle:@(Tr("다시 실행", "Redo")) action:@selector(redo:) keyEquivalent:@"Z"];
    [edit addItemWithTitle:@(Tr("오려두기", "Cut")) action:@selector(cut:) keyEquivalent:@"x"];
    [edit addItemWithTitle:@(Tr("복사", "Copy")) action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:@(Tr("붙여넣기", "Paste")) action:@selector(paste:) keyEquivalent:@"v"];
    [edit addItemWithTitle:@(Tr("전체 선택", "Select All")) action:@selector(selectAll:) keyEquivalent:@"a"];
    for (NSMenu* menu in @[ app, file, edit, run ]) {
        NSMenuItem* item = [[NSMenuItem alloc] init];
        item.submenu = menu;
        [bar addItem:item];
    }
    NSApp.mainMenu = bar;
}

- (void)saveMemo:(id)sender {
    [_memos save];
}
- (void)toggleLanguage:(id)sender {
    SetLanguage(CurrentLanguage() == Language::Korean ? Language::English : Language::Korean);
    [self buildMenu];
}
- (void)togglePlay:(id)sender {
    _game.playing ? [_game pause] : [_game play];
}
- (void)stepFrame:(id)sender {
    [_game step];
}
- (void)restart:(id)sender {
    [_game reload];
}

#pragma mark - 화면

- (void)layoutGameView {
    NSSize size = _metalView.bounds.size;
    // AppKit 좌표는 아래에서 위로 올라가므로, 위쪽 툴바 높이만 빼면 된다.
    NSRect rect = NSMakeRect(kSidebarWidth, 0, MAX(1, size.width - kSidebarWidth - kMemoPanelWidth),
                             MAX(1, size.height - kToolbarHeight));
    if (!NSEqualRects(rect, _game.view.frame)) _game.view.frame = rect;
}

- (void)drawToolbar:(ImVec2)size {
    ImGui::SetNextWindowPos(ImVec2(0, 0));
    ImGui::SetNextWindowSize(ImVec2(size.x, kToolbarHeight));
    ImGui::Begin("Toolbar", nullptr, ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove);
    ImGui::BeginDisabled(!_game.ready);
    if (ImGui::Button(_game.playing ? Tr("정지", "Pause") : Tr("재생", "Play"), ImVec2(72, 30))) [self togglePlay:nil];
    ImGui::SameLine();
    if (ImGui::Button(Tr("한 프레임 진행", "Next Frame"), ImVec2(120, 30))) [self stepFrame:nil];
    ImGui::EndDisabled();
    ImGui::SameLine();
    if (ImGui::Button(Tr("처음부터", "Restart"), ImVec2(84, 30))) [self restart:nil];
    ImGui::SameLine(0, 24);
    ImGui::AlignTextToFramePadding();
    const char* status = !_game.ready   ? Tr("불러오는 중", "Loading")
                         : _game.playing ? Tr("재생 중", "Playing")
                                         : Tr("정지됨", "Paused");
    ImGui::Text("%s %ld   %s %.2f%s   %s", Tr("프레임", "Frame"), (long)_game.frame, Tr("시간", "Time"),
                _game.timeMs / 1000.0, Tr("초", "s"), status);

    // 버튼에는 눌렀을 때 바뀔 언어를 그 언어로 표시한다.
    ImGui::SameLine(size.x - kLanguageButtonWidth - ImGui::GetStyle().WindowPadding.x);
    if (ImGui::Button(Tr("English", "한국어"), ImVec2(kLanguageButtonWidth, 30))) [self toggleLanguage:nil];
    ImGui::End();
}

// 확인 창이 뜨는 동안에도 화면은 계속 그려진다. ImGui로 그리는 도중에 창을 띄우면 그리기가 중첩되므로 미룬다.
- (void)runAfterDrawing:(SEL)action with:(id)argument {
    [self performSelector:action withObject:argument afterDelay:0];
}

- (void)drawGames:(NSArray<NSURL*>*)games {
    for (NSURL* file in games) {
        NSString* label = file.URLByDeletingLastPathComponent.lastPathComponent;
        if (![file.lastPathComponent isEqual:@"index.html"]) label = [label stringByAppendingFormat:@"/%@", file.lastPathComponent];
        ImGui::PushID(file.path.UTF8String);
        if (ImGui::Selectable(label.UTF8String, [file isEqual:_game.gameFile])) [self runAfterDrawing:@selector(openGame:) with:file];
        ImGui::PopID();
    }
}

- (void)drawSidebar:(ImVec2)size {
    ImGui::SetNextWindowPos(ImVec2(0, kToolbarHeight));
    ImGui::SetNextWindowSize(ImVec2(kSidebarWidth, size.y - kToolbarHeight));
    ImGui::Begin("Sidebar", nullptr, ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove);
    if (ImGui::Button(Tr("게임 불러오기…", "Import Game…"), ImVec2(-1, 30))) [self runAfterDrawing:@selector(importGame:) with:nil];
    if (_importError) ImGui::TextWrapped("%s", _importError.UTF8String);
    if (_recentGames.count) {
        ImGui::SeparatorText(Tr("최근 게임", "Recent Games"));
        [self drawGames:_recentGames];
    }
    ImGui::SeparatorText(Tr("시험용 게임", "Test Games"));
    [self drawGames:_testGames];
    if (_game.lastError) {
        ImGui::SeparatorText(Tr("오류", "Error"));
        ImGui::TextWrapped("%s", _game.lastError.UTF8String);
    }
    ImGui::End();
}

- (void)mtkView:(MTKView*)view drawableSizeWillChange:(CGSize)size {
}

- (void)drawInMTKView:(MTKView*)view {
    MTLRenderPassDescriptor* pass = view.currentRenderPassDescriptor;
    id<CAMetalDrawable> drawable = view.currentDrawable;
    if (!pass || !drawable) return;

    [self layoutGameView];

    // 게임 화면 위에서는 게임이 마우스 커서를 정하게 둔다.
    ImGuiIO& io = ImGui::GetIO();
    NSPoint mouse = [view convertPoint:_window.mouseLocationOutsideOfEventStream fromView:nil];
    if (NSPointInRect(mouse, _game.view.frame)) io.ConfigFlags |= ImGuiConfigFlags_NoMouseCursorChange;
    else io.ConfigFlags &= ~ImGuiConfigFlags_NoMouseCursorChange;

    ImGui_ImplMetal_NewFrame(pass);
    ImGui_ImplOSX_NewFrame(view);
    ImGui::NewFrame();
    [self drawToolbar:io.DisplaySize];
    [self drawSidebar:io.DisplaySize];
    [_memos drawAt:ImVec2(io.DisplaySize.x - kMemoPanelWidth, kToolbarHeight)
              size:ImVec2(kMemoPanelWidth, io.DisplaySize.y - kToolbarHeight)];
    ImGui::Render();

    id<MTLCommandBuffer> commands = [_queue commandBuffer];
    id<MTLRenderCommandEncoder> encoder = [commands renderCommandEncoderWithDescriptor:pass];
    ImGui_ImplMetal_RenderDrawData(ImGui::GetDrawData(), commands, encoder);
    [encoder endEncoding];
    [commands presentDrawable:drawable];
    [commands commit];
}

@end

int main() {
    @autoreleasepool {
        NSApplication* app = NSApplication.sharedApplication;
        app.activationPolicy = NSApplicationActivationPolicyRegular;
        AppDelegate* delegate = [[AppDelegate alloc] init];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}

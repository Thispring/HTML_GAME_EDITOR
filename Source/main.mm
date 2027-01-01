#import <Cocoa/Cocoa.h>
#import <MetalKit/MetalKit.h>

#import "GameView.h"
#import "Language.h"
#import "SelfTest.h"
#include "imgui.h"
#include "imgui_impl_metal.h"
#include "imgui_impl_osx.h"

static const float kToolbarHeight = 48.0f;
static const float kSidebarWidth = 240.0f;
static const float kLanguageButtonWidth = 84.0f;

@interface AppDelegate : NSObject <NSApplicationDelegate, MTKViewDelegate>
@end

@implementation AppDelegate {
    NSWindow* _window;
    MTKView* _metalView;
    id<MTLCommandQueue> _queue;
    GameView* _game;
    NSURL* _gamesDirectory;
    NSArray<NSString*>* _gameNames;
}

- (void)applicationDidFinishLaunching:(NSNotification*)notification {
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    if (!device) {
        fprintf(stderr, "%s\n", Tr("Metal을 지원하지 않는 Mac입니다.", "This Mac does not support Metal."));
        exit(1);
    }
    _queue = [device newCommandQueue];

    NSRect frame = NSMakeRect(0, 0, 1120, 680);
    _window = [[NSWindow alloc] initWithContentRect:frame
                                          styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                    NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                                            backing:NSBackingStoreBuffered
                                              defer:NO];
    _window.releasedWhenClosed = NO;
    _window.title = @"HTML Game Editor";
    _window.contentMinSize = NSMakeSize(720, 420);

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
    [_metalView addSubview:_game.webView];

    _gamesDirectory = [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"TestGames"];
    _gameNames = [[NSFileManager.defaultManager contentsOfDirectoryAtPath:_gamesDirectory.path error:nil]
        sortedArrayUsingSelector:@selector(compare:)];

    [self buildMenu];
    [_window center];
    [_window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];

    NSArray<NSString*>* arguments = NSProcessInfo.processInfo.arguments;
    NSUInteger selfTest = [arguments indexOfObject:@"--selftest"];
    if (selfTest != NSNotFound && selfTest + 1 < arguments.count) {
        NSArray<NSString*>* names =
            [arguments subarrayWithRange:NSMakeRange(selfTest + 1, arguments.count - selfTest - 1)];
        // 창이 완전히 가려지면 macOS가 웹뷰의 화면 갱신을 멈춘다.
        // 검증 중에는 창을 항상 위에 두고, 동시에 실행되는 창끼리도 가리지 않게 어긋나게 둔다.
        _window.level = NSFloatingWindowLevel;
        NSPoint origin = _window.frame.origin;
        CGFloat offset = 80.0 * [_gameNames indexOfObject:names[0]];
        [_window setFrameOrigin:NSMakePoint(origin.x + offset, origin.y - offset)];
        [self layoutGameView];
        RunSelfTest(_game, _gamesDirectory, names);
    } else if (_gameNames.count) {
        [self openGame:_gameNames[0]];
    }
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication*)sender {
    return YES;
}

- (void)openGame:(NSString*)name {
    NSURL* folder = [_gamesDirectory URLByAppendingPathComponent:name];
    [_game loadGame:[folder URLByAppendingPathComponent:@"index.html"]];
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
    for (NSMenu* menu in @[ app, run ]) {
        NSMenuItem* item = [[NSMenuItem alloc] init];
        item.submenu = menu;
        [bar addItem:item];
    }
    NSApp.mainMenu = bar;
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
    NSRect rect = NSMakeRect(kSidebarWidth, 0, MAX(1, size.width - kSidebarWidth),
                             MAX(1, size.height - kToolbarHeight));
    if (!NSEqualRects(rect, _game.webView.frame)) _game.webView.frame = rect;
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

- (void)drawSidebar:(ImVec2)size {
    ImGui::SetNextWindowPos(ImVec2(0, kToolbarHeight));
    ImGui::SetNextWindowSize(ImVec2(kSidebarWidth, size.y - kToolbarHeight));
    ImGui::Begin("Sidebar", nullptr, ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove);
    ImGui::SeparatorText(Tr("시험용 게임", "Test Games"));
    NSString* current = _game.gameURL.URLByDeletingLastPathComponent.lastPathComponent;
    for (NSString* name in _gameNames) {
        if (ImGui::Selectable(name.UTF8String, [name isEqual:current])) [self openGame:name];
    }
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
    if (NSPointInRect(mouse, _game.webView.frame)) io.ConfigFlags |= ImGuiConfigFlags_NoMouseCursorChange;
    else io.ConfigFlags &= ~ImGuiConfigFlags_NoMouseCursorChange;

    ImGui_ImplMetal_NewFrame(pass);
    ImGui_ImplOSX_NewFrame(view);
    ImGui::NewFrame();
    [self drawToolbar:io.DisplaySize];
    [self drawSidebar:io.DisplaySize];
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

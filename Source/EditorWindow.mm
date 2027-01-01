#import "EditorWindow.h"
#import "Controls.h"
#import "Fonts.h"
#import "Language.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include "imgui_impl_metal.h"
#include "imgui_impl_osx.h"

static const float kToolbarHeight = 48.0f;
static const float kSidebarWidth = 240.0f;
static const float kMemoPanelWidth = 320.0f;
static const float kLanguageMenuWidth = 170.0f;
// 이보다 좁은 창에서는 게임 화면을 넓게 쓰도록 게임 목록을 접는다.
static const float kNarrowWidth = 960.0f;
static const NSSize kMinimumSize = {720, 600}; // 13~14인치 화면에서 두 창을 나란히 놓을 수 있는 폭

// 게임이 preventDefault()를 부르지 않은 키는 WebKit이 창으로 되돌려 보내고, 창은 기본적으로 경고음을 낸다.
@interface EditorWindow : NSWindow
@end

@implementation EditorWindow
- (void)keyDown:(NSEvent*)event {
    // 게임이나 입력창이 쓰지 않은 키는 경고음 없이 무시한다.
}
@end

@implementation EditorApplication
- (void)sendEvent:(NSEvent*)event {
    id<NSWindowDelegate> controller = event.window.delegate;
    if ([controller isKindOfClass:EditorWindowController.class]) [(EditorWindowController*)controller makeCurrent];
    [super sendEvent:event];
}
@end

@interface EditorWindowController ()
@property(nonatomic, readonly, weak) id<EditorWindowOwner> owner;
@end

@implementation EditorWindowController {
    MTKView* _metalView;
    id<MTLCommandQueue> _queue;
    ImGuiContext* _context;
    NSString* _importError;
    BOOL _sidebarVisible;
    BOOL _narrow;
}

- (instancetype)initWithOwner:(id<EditorWindowOwner>)owner device:(id<MTLDevice>)device memoDirectory:(NSURL*)directory {
    self = [super init];
    _owner = owner;
    _queue = [device newCommandQueue];
    _sidebarVisible = YES;

    NSRect frame = NSMakeRect(0, 0, 1400, 760);
    _window = [[EditorWindow alloc] initWithContentRect:frame
                                          styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                    NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                                            backing:NSBackingStoreBuffered
                                              defer:NO];
    _window.releasedWhenClosed = NO;
    _window.title = @"HTML Game Editor";
    _window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    _window.contentMinSize = kMinimumSize;
    _window.tabbingMode = NSWindowTabbingModeDisallowed;
    _window.delegate = self;

    _metalView = [[MTKView alloc] initWithFrame:frame device:device];
    _metalView.clearColor = MTLClearColorMake(0.07, 0.07, 0.08, 1);
    _metalView.delegate = self;
    _window.contentView = _metalView;

    IMGUI_CHECKVERSION();
    _context = ImGui::CreateContext();
    [self makeCurrent];
    ImGui::StyleColorsDark();
    ImGui::GetIO().IniFilename = nullptr;
    ImGui_ImplMetal_Init(device);
    ImGui_ImplOSX_Init(_metalView);

    _game = [[GameView alloc] init];
    [_metalView addSubview:_game.view];
    _memos = [[MemoPanel alloc] initWithHost:_metalView game:_game directory:directory];
    [self layoutGameView];
    return self;
}

- (void)makeCurrent {
    ImGui::SetCurrentContext(_context);
}

#pragma mark - 창

- (BOOL)windowShouldClose:(NSWindow*)window {
    return [_memos confirmDiscard];
}

- (void)windowDidResignKey:(NSNotification*)notification {
    // 마우스가 다른 창으로 옮겨 갔을 때 버튼이 눌리거나 가리킨 모양으로 남지 않게 한다.
    [self makeCurrent];
    ImGui::GetIO().AddFocusEvent(false);
}

- (void)windowDidBecomeKey:(NSNotification*)notification {
    [self makeCurrent];
    ImGui::GetIO().AddFocusEvent(true);
}

- (void)windowWillClose:(NSNotification*)notification {
    __attribute__((objc_precise_lifetime)) EditorWindowController* keep = self; // 앱이 목록에서 지워도 끝까지 살아 있게 한다
    _metalView.paused = YES;
    _metalView.delegate = nil;
    _window.delegate = nil;
    [_game close];

    [self makeCurrent];
    // ImGui의 macOS 코드가 창을 붙잡고 놓지 않으므로 직접 놓는다.
    ImGuiViewport* viewport = ImGui::GetMainViewport();
    void* retained = viewport->PlatformHandle;
    viewport->PlatformHandle = viewport->PlatformHandleRaw = nullptr;
    ImGui_ImplMetal_Shutdown();
    ImGui_ImplOSX_Shutdown();
    ImGui::DestroyContext(_context);
    _context = nullptr;
    if (retained) CFRelease(retained);

    [_owner windowDidClose:keep];
}

#pragma mark - 게임 열기

static NSString* GameName(NSURL* htmlFile) {
    NSString* name = htmlFile.URLByDeletingLastPathComponent.lastPathComponent;
    return [htmlFile.lastPathComponent isEqual:@"index.html"] ? name : [name stringByAppendingFormat:@"/%@", htmlFile.lastPathComponent];
}

- (void)openGame:(NSURL*)htmlFile {
    if (!_context) return; // 그사이 창을 닫았다
    if (![htmlFile isEqual:_game.gameFile]) {
        if ([_owner showWindowWithGame:htmlFile except:self]) return;
        if (![_memos confirmDiscard]) return;
        [_memos openGameFile:htmlFile];
        _window.title = [GameName(htmlFile) stringByAppendingString:@" — HTML Game Editor"];
        if (_narrow) _sidebarVisible = NO;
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
    _importError = nil;
    [_owner addRecentGame:file];
    [self openGame:file];
}

#pragma mark - 메뉴 동작

- (void)saveMemo:(id)sender {
    [_memos save];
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

- (void)toggleSidebarVisible:(id)sender {
    _sidebarVisible = !_sidebarVisible;
}

#pragma mark - 화면

- (void)layoutGameView {
    NSSize size = _metalView.bounds.size;
    BOOL narrow = size.width < kNarrowWidth;
    if (narrow != _narrow) {
        _narrow = narrow;
        _sidebarVisible = !narrow || !_game.gameFile;
    }
    float left = _sidebarVisible ? kSidebarWidth : 0;
    // AppKit 좌표는 아래에서 위로 올라가므로, 위쪽 툴바 높이만 빼면 된다.
    NSRect rect = NSMakeRect(left, 0, MAX(1, size.width - left - kMemoPanelWidth), MAX(1, size.height - kToolbarHeight));
    if (!NSEqualRects(rect, _game.view.frame)) _game.view.frame = rect;
    BOOL empty = !_game.gameFile;
    if (_game.view.hidden != empty) _game.view.hidden = empty;
}

// 게임 목록을 접고 펴는 버튼. 글꼴에 없는 모양이라 직접 그린다.
- (BOOL)drawSidebarButton {
    ImVec2 origin = ImGui::GetCursorScreenPos();
    bool pressed = ImGui::Button("##sidebar", ImVec2(34, 30));
    for (int i = 0; i < 3; i++) {
        float y = origin.y + 9.5f + 5 * i;
        ImGui::GetWindowDrawList()->AddLine(ImVec2(origin.x + 10, y), ImVec2(origin.x + 24, y), ImGui::GetColorU32(ImGuiCol_Text), 1.5f);
    }
    return pressed;
}

// 폭에 들어가는 만큼만 보여준다. 좁으면 시간, 프레임 순서로 뺀다.
- (void)drawStatus:(float)width {
    NSString* status = !_game.ready   ? TrString("불러오는 중", "Loading")
                       : _game.playing ? TrString("재생 중", "Playing")
                                       : TrString("정지됨", "Paused");
    NSString* frame = [NSString stringWithFormat:@"%@ %ld", TrString("프레임", "Frame"), (long)_game.frame];
    NSString* time = [NSString stringWithFormat:@"%@ %.2f%@", TrString("시간", "Time"), _game.timeMs / 1000.0, TrString("초", "s")];
    for (NSArray<NSString*>* parts in @[ @[ frame, time, status ], @[ frame, status ], @[ status ] ]) {
        NSString* text = [parts componentsJoinedByString:@"   "];
        if (ImGui::CalcTextSize(text.UTF8String).x > width) continue;
        ImGui::TextUnformatted(text.UTF8String);
        return;
    }
}

- (void)drawToolbar:(ImVec2)size {
    ImGui::SetNextWindowPos(ImVec2(0, 0));
    ImGui::SetNextWindowSize(ImVec2(size.x, kToolbarHeight));
    ImGui::Begin("Toolbar", nullptr, ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove);
    if ([self drawSidebarButton]) _sidebarVisible = !_sidebarVisible;
    ImGui::SameLine();
    ImGui::BeginDisabled(!_game.ready);
    const char* play = Tr("재생", "Play");
    const char* pause = Tr("정지", "Pause");
    float playWidth = MAX(ButtonWidth(play, 72), ButtonWidth(pause, 72)); // 글자가 바뀌어도 옆 버튼이 움직이지 않게 한다
    if (ImGui::Button(_game.playing ? pause : play, ImVec2(playWidth, 30))) [self togglePlay:nil];
    ImGui::SameLine();
    const char* step = Tr("한 프레임 진행", "Next Frame");
    if (ImGui::Button(step, ImVec2(ButtonWidth(step, 120), 30))) [self stepFrame:nil];
    ImGui::EndDisabled();
    ImGui::SameLine();
    const char* restart = Tr("처음부터", "Restart");
    if (ImGui::Button(restart, ImVec2(ButtonWidth(restart, 84), 30))) [self restart:nil];
    float right = size.x - kLanguageMenuWidth - ImGui::GetStyle().WindowPadding.x;
    if (_game.gameFile) {
        ImGui::SameLine(0, 24);
        ImGui::AlignTextToFramePadding();
        [self drawStatus:right - ImGui::GetCursorPosX() - ImGui::GetStyle().ItemSpacing.x];
    }

    ImGui::SameLine(right);
    NSMutableArray<NSString*>* languages = [NSMutableArray array];
    NSInteger current = 0;
    for (const LanguageInfo& info : kLanguages) {
        if (info.language == CurrentLanguage()) current = languages.count;
        [languages addObject:@(info.name)];
    }
    Dropdown("language", _metalView, kLanguageMenuWidth, languages, current, ^(NSInteger index) {
        SetLanguage(kLanguages[index].language);
        [self.owner languageDidChange];
    });
    ImGui::End();
}

// 확인 창이 뜨는 동안에도 화면은 계속 그려진다. ImGui로 그리는 도중에 창을 띄우면 그리기가 중첩되므로 미룬다.
- (void)runAfterDrawing:(SEL)action with:(id)argument {
    [self performSelector:action withObject:argument afterDelay:0];
}

- (void)drawGames:(NSArray<NSURL*>*)games {
    for (NSURL* file in games) {
        ImGui::PushID(file.path.UTF8String);
        if (ImGui::Selectable(GameName(file).UTF8String, [file isEqual:_game.gameFile])) [self runAfterDrawing:@selector(openGame:) with:file];
        if (ImGui::IsItemHovered() && ImGui::IsMouseReleased(ImGuiMouseButton_Right)) {
            id<EditorWindowOwner> owner = _owner;
            ShowMenu(_metalView, ImGui::GetMousePos(), 0, @[ TrString("새 창에서 열기", "Open in New Window") ], -1,
                     ^(NSInteger) { [owner openWindowWithGame:file]; });
        }
        ImGui::PopID();
    }
}

- (void)drawSidebar:(ImVec2)size {
    ImGui::SetNextWindowPos(ImVec2(0, kToolbarHeight));
    ImGui::SetNextWindowSize(ImVec2(kSidebarWidth, size.y - kToolbarHeight));
    ImGui::Begin("Sidebar", nullptr, ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove);
    if (ImGui::Button(Tr("게임 불러오기…", "Import Game…"), ImVec2(-1, 30))) [self runAfterDrawing:@selector(importGame:) with:nil];
    if (_importError) ImGui::TextWrapped("%s", _importError.UTF8String);
    if (_owner.recentGames.count) {
        ImGui::SeparatorText(Tr("최근 게임", "Recent Games"));
        [self drawGames:_owner.recentGames];
    }
    ImGui::SeparatorText(Tr("시험용 게임", "Test Games"));
    [self drawGames:_owner.testGames];
    if (_game.lastError) {
        ImGui::SeparatorText(Tr("오류", "Error"));
        ImGui::TextWrapped("%s", _game.lastError.UTF8String);
    }
    ImGui::End();
}

- (void)drawEmptyMessage {
    const char* text = Tr("왼쪽 목록에서 게임을 고르세요.", "Choose a game from the list on the left.");
    NSRect area = _game.view.frame;
    float wrap = MAX(1, area.size.width - 24);
    ImVec2 size = ImGui::CalcTextSize(text, nullptr, false, wrap);
    ImVec2 position(area.origin.x + (area.size.width - size.x) / 2, kToolbarHeight + (area.size.height - size.y) / 2);
    ImGui::GetBackgroundDrawList()->AddText(ImGui::GetFont(), ImGui::GetFontSize(), position,
                                            ImGui::GetColorU32(ImGuiCol_TextDisabled), text, nullptr, wrap);
}

// 마우스가 이 창의 게임 화면 밖, 에디터 부분을 가리키는지 확인한다.
// 게임 화면에서는 게임이, 다른 창에서는 그 창이 마우스 커서를 정해야 한다.
- (BOOL)ownsMouseCursor {
    NSPoint mouse = [_metalView convertPoint:_window.mouseLocationOutsideOfEventStream fromView:nil];
    if (!NSPointInRect(mouse, _metalView.bounds)) return NO;
    if (!_game.view.hidden && NSPointInRect(mouse, _game.view.frame)) return NO;
    return [NSWindow windowNumberAtPoint:NSEvent.mouseLocation belowWindowWithWindowNumber:0] == _window.windowNumber;
}

- (void)mtkView:(MTKView*)view drawableSizeWillChange:(CGSize)size {
}

- (void)drawInMTKView:(MTKView*)view {
    MTLRenderPassDescriptor* pass = view.currentRenderPassDescriptor;
    id<CAMetalDrawable> drawable = view.currentDrawable;
    if (!pass || !drawable) return;

    [self layoutGameView];
    [self makeCurrent];
    ImGuiIO& io = ImGui::GetIO();
    io.FontDefault = FontFor(CurrentLanguage()); // 다른 창에서 언어를 바꿔도 바로 따라간다
    if (self.ownsMouseCursor) io.ConfigFlags &= ~ImGuiConfigFlags_NoMouseCursorChange;
    else io.ConfigFlags |= ImGuiConfigFlags_NoMouseCursorChange;

    ImGui_ImplMetal_NewFrame(pass);
    ImGui_ImplOSX_NewFrame(view);
    ImGui::NewFrame();
    [self drawToolbar:io.DisplaySize];
    if (_sidebarVisible) [self drawSidebar:io.DisplaySize];
    if (!_game.gameFile) [self drawEmptyMessage];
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

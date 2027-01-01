#import "MemoPanel.h"
#import "Controls.h"
#import "Language.h"

@implementation MemoPanel {
    NSView* _host;
    GameView* _game;
    NSURL* _directory;
    MemoStore* _store;
    NSScrollView* _textField;
    NSScrollView* _keepField;

    GamePick* _draft; // 새로 작성 중인 메모의 위치
    NSData* _draftImage;
    BOOL _capturing;
    NSString* _draftText; // 기존 메모를 고치는 동안 잠시 보관하는 작성 중인 글
    NSString* _draftKeep;
    Memo* _editing; // 고치고 있는 기존 메모
    NSString* _status;
}

- (instancetype)initWithHost:(NSView*)host game:(GameView*)game directory:(NSURL*)directory {
    self = [super init];
    _host = host;
    _game = game;
    _directory = directory;
    _textField = [self makeTextField];
    _keepField = [self makeTextField];
    __weak MemoPanel* weakSelf = self;
    game.onPick = ^(GamePick* pick) { [weakSelf startDraft:pick]; };
    return self;
}

- (NSScrollView*)makeTextField {
    NSScrollView* scroll = [NSTextView scrollableTextView];
    scroll.borderType = NSLineBorder;
    scroll.hidden = YES;
    NSTextView* text = scroll.documentView;
    text.richText = NO;
    text.allowsUndo = YES;
    text.font = [NSFont systemFontOfSize:14];
    text.textContainerInset = NSMakeSize(2, 4);
    // 코드나 수치를 적을 때 글자가 저절로 바뀌지 않게 한다.
    text.automaticQuoteSubstitutionEnabled = NO;
    text.automaticDashSubstitutionEnabled = NO;
    text.automaticTextReplacementEnabled = NO;
    [_host addSubview:scroll];
    return scroll;
}

static NSString* Text(NSScrollView* field) {
    NSString* text = [((NSTextView*)field.documentView).string copy];
    return [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static void SetText(NSScrollView* field, NSString* text) {
    NSTextView* view = field.documentView;
    view.string = text ?: @"";
    [view.undoManager removeAllActionsWithTarget:view.textStorage];
}

- (void)setFields:(NSString*)text keep:(NSString*)keep {
    SetText(_textField, text);
    SetText(_keepField, keep);
}

#pragma mark - 동작

- (void)openGameFile:(NSURL*)htmlFile {
    _store = [[MemoStore alloc] initWithGameFile:htmlFile directory:_directory];
    _editing = nil;
    _status = nil;
    [self clearDraft];
}

- (void)clearDraft {
    _draft = nil;
    _draftImage = nil;
    _capturing = NO;
    _draftText = _draftKeep = nil;
    [self setFields:nil keep:nil];
    [_game clearMarker];
}

- (void)cancelDraft {
    if ([self confirmDiscard]) [self clearDraft];
}

- (BOOL)hasUnsavedDraft {
    // 기존 메모를 고치는 동안에는 작성 중이던 글을 따로 보관한다.
    NSString* text = _editing ? _draftText : Text(_textField);
    NSString* keep = _editing ? _draftKeep : Text(_keepField);
    return _draft && (text.length || keep.length);
}

- (BOOL)confirmDiscard {
    if (![self finishEditing]) return NO;
    if (!self.hasUnsavedDraft) return YES;
    NSAlert* alert = [[NSAlert alloc] init];
    alert.messageText = @(Tr("작성 중인 메모를 버릴까요?", "Discard the memo you are writing?"));
    alert.informativeText = @(Tr("저장하지 않은 내용은 되돌릴 수 없습니다.", "Unsaved text cannot be recovered."));
    [alert addButtonWithTitle:@(Tr("계속 작성", "Keep Writing"))];
    [alert addButtonWithTitle:@(Tr("버리기", "Discard"))];
    return [alert runModal] == NSAlertSecondButtonReturn;
}

- (void)startDraft:(GamePick*)pick {
    if (!_store || ![self finishEditing]) return;
    // 위치를 다시 골라도 이미 쓴 글은 그대로 둔다.
    _draft = pick;
    _draftImage = nil;
    _capturing = YES;
    _status = nil;
    [_game captureForPick:pick completion:^(NSData* png) {
        if (self->_draft != pick) return;
        self->_draftImage = png;
        self->_capturing = NO;
        if (!png) self->_status = @(Tr("스크린샷을 만들지 못했습니다.", "Could not take a screenshot."));
    }];
    [_host.window makeFirstResponder:_textField.documentView];
}

- (void)edit:(Memo*)memo {
    if (_editing == memo || ![self finishEditing]) return;
    _draftText = Text(_textField);
    _draftKeep = Text(_keepField);
    _editing = memo;
    _status = nil;
    [self setFields:memo.text keep:memo.keep];
}

// 고치던 메모를 저장하고 작성 중이던 글로 돌아간다. 저장하지 못하면 NO.
- (BOOL)finishEditing {
    if (!_editing) return YES;
    NSString* text = Text(_textField);
    NSString* keep = Text(_keepField);
    BOOL changed = ![text isEqual:_editing.text] || ![keep isEqual:_editing.keep];
    if (changed && text.length) { // 내용을 모두 지웠다면 원래 글을 유지한다
        NSString *oldText = _editing.text, *oldKeep = _editing.keep;
        _editing.text = text;
        _editing.keep = keep;
        if (![self store:_editing image:nil]) {
            _editing.text = oldText;
            _editing.keep = oldKeep;
            return NO;
        }
    }
    [self leaveEditing];
    return YES;
}

- (void)leaveEditing {
    _editing = nil;
    [self setFields:_draftText keep:_draftKeep];
    _draftText = _draftKeep = nil;
}

- (BOOL)store:(Memo*)memo image:(NSData*)png {
    NSError* error = nil;
    if ([_store save:memo screenshot:png error:&error]) return YES;
    _status = [NSString stringWithFormat:@"%@: %@", TrString("저장하지 못했습니다", "Could not save"), error.localizedDescription];
    return NO;
}

- (BOOL)canSave {
    return (_editing || (_draft && !_capturing)) && Text(_textField).length > 0;
}

- (void)save {
    [_host.window makeFirstResponder:nil]; // 조합 중인 한글을 확정한다
    if (!self.canSave) return;
    if (_editing) {
        if ([self finishEditing]) _status = @(Tr("메모를 수정했습니다.", "Memo updated."));
        return;
    }
    Memo* memo = [[Memo alloc] init];
    memo.createdAt = NSDate.date;
    memo.pick = _draft;
    memo.text = Text(_textField);
    memo.keep = Text(_keepField);
    memo.included = YES;
    if (![self store:memo image:_draftImage]) return;
    [self clearDraft];
    _status = [NSString stringWithFormat:@(Tr("%ld번 메모를 저장했습니다.", "Saved memo %ld.")), (long)memo.number];
}

- (void)removeEditing {
    NSError* error = nil;
    if (![_store remove:_editing error:&error]) {
        _status = error.localizedDescription;
        return;
    }
    [self leaveEditing];
    _status = @(Tr("메모를 휴지통으로 옮겼습니다.", "Moved the memo to the Trash."));
}

- (void)exportRequest {
    if ([self finishEditing]) [self exportWithEncoding:RequestEncoding.selected];
}

- (void)exportWithEncoding:(RequestEncoding*)encoding {
    NSError* error = nil;
    NSString* text = nil;
    NSArray<NSString*>* unsupported = nil;
    NSURL* file = [_store exportRequestWithEncoding:encoding text:&text unsupported:&unsupported error:&error];
    if (unsupported) {
        if ([self confirmUTF8InsteadOf:encoding unsupported:unsupported]) [self exportWithEncoding:RequestEncoding.all[0]];
        return;
    }
    if (!file) {
        _status = [NSString stringWithFormat:@"%@: %@", TrString("내보내지 못했습니다", "Could not export"), error.localizedDescription];
        return;
    }
    // 클립보드는 유니코드로 전달되므로 파일 인코딩의 영향을 받지 않는다.
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard setString:text forType:NSPasteboardTypeString];
    [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[ file ]];
    _status = @(Tr("요청문을 복사했습니다. AI에게 붙여 넣으세요.", "Request copied. Paste it to your AI."));
}

- (BOOL)confirmUTF8InsteadOf:(RequestEncoding*)encoding unsupported:(NSArray<NSString*>*)characters {
    const NSUInteger shown = 10;
    NSString* list = [[characters subarrayWithRange:NSMakeRange(0, MIN(shown, characters.count))] componentsJoinedByString:@"  "];
    if (characters.count > shown) list = [list stringByAppendingString:@"  …"];
    NSAlert* alert = [[NSAlert alloc] init];
    alert.messageText = [NSString stringWithFormat:TrString("%@에 담을 수 없는 글자가 있습니다.", "Some characters cannot be saved as %@."), encoding.name];
    alert.informativeText = [NSString stringWithFormat:@"%@\n\n%@", list,
                             TrString("이번만 UTF-8로 내보낼까요?", "Export as UTF-8 this time?")];
    [alert addButtonWithTitle:TrString("UTF-8로 내보내기", "Export as UTF-8")];
    [alert addButtonWithTitle:TrString("취소", "Cancel")];
    return [alert runModal] == NSAlertFirstButtonReturn;
}

#pragma mark - 화면

// ImGui 배치에서 자리를 잡고, 그 위치에 macOS 입력창을 올린다.
- (void)placeField:(NSScrollView*)field height:(float)height {
    ImVec2 origin = ImGui::GetCursorScreenPos();
    float width = ImGui::GetContentRegionAvail().x;
    ImGui::Dummy(ImVec2(width, height));
    NSRect rect = NSMakeRect(origin.x, _host.bounds.size.height - origin.y - height, width, height);
    if (!NSEqualRects(rect, field.frame)) field.frame = rect;
}

- (void)drawForm {
    GamePick* pick = _editing ? _editing.pick : _draft;
    if (_editing) ImGui::SeparatorText([NSString stringWithFormat:@(Tr("메모 %ld 수정", "Edit Memo %ld")), (long)_editing.number].UTF8String);
    else ImGui::SeparatorText(Tr("새 메모", "New Memo"));

    if (!pick) {
        ImGui::TextWrapped("%s", Tr("게임을 정지하고, 고치고 싶은 곳을 클릭하세요.", "Pause the game, then click what you want to change."));
        ImGui::BeginDisabled(!_game.ready || _game.playing);
        if (ImGui::Button(Tr("화면 전체에 메모", "Memo on Whole Screen"), ImVec2(-1, 30))) [_game pickWholeScreen];
        ImGui::EndDisabled();
        return;
    }

    ImGui::Text("%s %ld   %.2f%s", Tr("프레임", "Frame"), (long)pick.frame, pick.timeMs / 1000.0, Tr("초", "s"));
    NSString* selector = [pick.target[@"selector"] description];
    if (!pick.hasPosition) ImGui::TextUnformatted(Tr("화면 전체", "Whole screen"));
    else ImGui::TextWrapped("(%.0f, %.0f)  %s", pick.position.x, pick.position.y, selector.UTF8String ?: "");

    ImGui::Spacing();
    ImGui::TextUnformatted(Tr("수정할 내용", "What to change"));
    [self placeField:_textField height:110];
    ImGui::TextUnformatted(Tr("유지할 것 (선택)", "What to keep (optional)"));
    [self placeField:_keepField height:56];
    ImGui::Spacing();

    ImGui::BeginDisabled(!self.canSave);
    const char* save = Tr("저장", "Save");
    if (ImGui::Button(save, ImVec2(ButtonWidth(save, 72), 30))) [self save];
    ImGui::EndDisabled();
    ImGui::SameLine();
    const char* close = _editing ? Tr("닫기", "Close") : Tr("취소", "Cancel");
    if (ImGui::Button(close, ImVec2(ButtonWidth(close, 72), 30))) {
        if (_editing) [self finishEditing];
        else [self performSelector:@selector(cancelDraft) withObject:nil afterDelay:0]; // 그리는 도중에 확인 창을 띄우지 않는다
    }
    if (_editing) {
        const char* open = Tr("그림", "Image");
        const char* remove = Tr("삭제", "Delete");
        NSURL* image = [_store screenshotFor:_editing];
        // 글자가 긴 언어에서는 나머지 버튼을 다음 줄에 둔다.
        float spacing = ImGui::GetStyle().ItemSpacing.x;
        float rest = spacing + ButtonWidth(remove, 60) + (image ? ButtonWidth(open, 60) + spacing : 0);
        float right = ImGui::GetCursorScreenPos().x + ImGui::GetContentRegionAvail().x;
        if (ImGui::GetItemRectMax().x + rest <= right) ImGui::SameLine();
        if (image) {
            if (ImGui::Button(open, ImVec2(ButtonWidth(open, 60), 30))) [NSWorkspace.sharedWorkspace openURL:image];
            ImGui::SameLine();
        }
        if (ImGui::Button(remove, ImVec2(ButtonWidth(remove, 60), 30))) [self removeEditing];
    }
}

- (void)drawList {
    ImGui::SeparatorText(Tr("저장한 메모", "Saved Memos"));
    const float footer = 116;
    ImGui::BeginChild("memos", ImVec2(0, -footer));
    NSInteger included = 0;
    if (!_store.memos.count) ImGui::TextDisabled("%s", Tr("아직 메모가 없습니다.", "No memos yet."));
    for (Memo* memo in [_store.memos copy]) {
        ImGui::PushID((int)memo.number);
        bool checked = memo.included;
        if (ImGui::Checkbox("##included", &checked)) {
            memo.included = checked;
            if (![self store:memo image:nil]) memo.included = !checked;
        }
        ImGui::SameLine();
        ImVec2 cursor = ImGui::GetCursorPos();
        if (ImGui::Selectable("##memo", memo == _editing, 0, ImVec2(0, ImGui::GetFrameHeight()))) [self edit:memo];
        ImGui::SetCursorPos(cursor);
        ImGui::AlignTextToFramePadding();
        NSString* line = [memo.text componentsSeparatedByString:@"\n"][0];
        ImGui::TextUnformatted([NSString stringWithFormat:@"%ld. %@", (long)memo.number, line].UTF8String);
        ImGui::PopID();
        included += memo.included;
    }
    ImGui::EndChild();

    ImGui::AlignTextToFramePadding();
    ImGui::TextUnformatted(Tr("파일 인코딩", "File encoding"));
    ImGui::SameLine();
    NSArray<RequestEncoding*>* encodings = RequestEncoding.all;
    Dropdown("encoding", _host, 0, [encodings valueForKey:@"name"], [encodings indexOfObject:RequestEncoding.selected],
             ^(NSInteger index) { RequestEncoding.selected = encodings[index]; });

    ImGui::BeginDisabled(included == 0);
    NSString* label = [NSString stringWithFormat:@(Tr("AI 요청문 내보내기 (%ld개)", "Export AI Request (%ld)")), (long)included];
    if (ImGui::Button([label stringByAppendingString:@"###export"].UTF8String, ImVec2(-1, 30))) {
        [self performSelector:@selector(exportRequest) withObject:nil afterDelay:0]; // 그리는 도중에 확인 창을 띄우지 않는다
    }
    ImGui::EndDisabled();
    if (_status) ImGui::TextWrapped("%s", _status.UTF8String);
}

- (void)drawAt:(ImVec2)position size:(ImVec2)size {
    ImGui::SetNextWindowPos(position);
    ImGui::SetNextWindowSize(size);
    ImGui::Begin("Memo", nullptr, ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove);
    [self drawForm];
    BOOL hidden = !_editing && !_draft;
    for (NSScrollView* field in @[ _textField, _keepField ]) {
        if (field.hidden != hidden) field.hidden = hidden;
    }
    [self drawList];
    ImGui::End();
}

@end

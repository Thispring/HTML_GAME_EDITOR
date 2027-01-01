# HTML_GAME_EDITOR

HTML 게임을 정지된 화면으로 불러와 프레임마다 AI 수정 요청을 메모하는 macOS 에디터입니다.
현재는 2단계로, 게임을 불러와 메모를 남기고 AI 요청문으로 내보낼 수 있습니다. AI가 직접 수정하는 기능은 아직 없습니다. 전체 설계는 [설계 문서](_ProjectDocs/DESIGN.md)에 있습니다.

## 빌드와 실행

Xcode와 CMake 3.24 이상이 필요합니다.

```bash
cmake -S . -B build && cmake --build build -j8
```

```bash
open build/HTMLGameEditor.app
```

## 사용 방법

1. **게임 불러오기**로 게임 폴더를 고릅니다. 시작 파일이 `index.html`이 아니면 HTML 파일을 직접 고릅니다.
2. 게임을 재생하다가 고치고 싶은 장면에서 정지합니다.
3. 고칠 곳을 클릭하고 오른쪽에 메모를 적어 저장합니다.
4. **AI 요청문 내보내기**를 누르면 요청문이 복사됩니다. Claude Code 같은 에이전트에 붙여 넣으세요. 채팅형 AI에는 함께 열리는 폴더의 스크린샷도 첨부하세요.

빌드가 필요한 프로젝트(React, TypeScript 등)는 빌드 결과물 폴더를 불러와야 합니다.

| 단축키 | 동작 |
|---|---|
| ⌘O | 게임 불러오기 |
| ⌘S | 메모 저장 |
| ⌘P | 재생/정지 |
| ⌘] | 한 프레임 진행 |
| ⌘R | 처음부터 |

툴바 오른쪽 버튼으로 한국어와 영어를 전환합니다. 선택한 언어는 다음 실행에도 유지되고, 처음에는 macOS 언어를 따릅니다(한국어가 아니면 영어).

## 자동 검증

앱 창이 잠시 열렸다가 결과를 출력하고 닫힙니다.

```bash
ctest --test-dir build -j4 --output-on-failure
```

## 폴더

- `Source/`: 앱 코드
- `Resources/time_control.js`: 게임에 주입하는 시간 제어 코드
- `TestGames/`, `Tests/`: 시험용 게임과 자동 검증
- `Support/`: 앱 정보 파일(Info.plist)
- `ThirdParty/imgui/`: Dear ImGui

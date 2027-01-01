# HTML_GAME_EDITOR

HTML 게임을 정지된 화면으로 불러와 프레임마다 AI 수정 요청을 메모하는 macOS 에디터입니다.
현재는 1단계로, 시험용 게임의 정지, 재생, 한 프레임 진행이 됩니다. 전체 설계는 [설계 문서](_ProjectDocs/DESIGN.md)에 있습니다.

## 빌드와 실행

Xcode와 CMake 3.24 이상이 필요합니다.

```bash
cmake -S . -B build && cmake --build build -j8
```

```bash
open build/HTMLGameEditor.app
```

| 단축키 | 동작 |
|---|---|
| ⌘P | 재생/정지 |
| ⌘] | 한 프레임 진행 |
| ⌘R | 처음부터 |

툴바 오른쪽 버튼으로 한국어와 영어를 전환합니다. 선택한 언어는 다음 실행에도 유지되고, 처음에는 macOS 언어를 따릅니다(한국어가 아니면 영어).

## 자동 검증

앱 창이 잠시 열렸다가 결과를 출력하고 닫힙니다.

```bash
ctest --test-dir build -j2 --output-on-failure
```

## 폴더

- `Source/`: 앱 코드
- `Resources/time_control.js`: 게임에 주입하는 시간 제어 코드
- `TestGames/`, `Tests/`: 시험용 게임과 자동 검증
- `ThirdParty/imgui/`: Dear ImGui

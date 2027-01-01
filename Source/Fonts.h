#pragma once
#include "Language.h"
#include "imgui.h"

// 현재 창(ImGui 상태)에서 쓸, 언어에 맞는 글꼴. 없는 글자는 다른 언어의 글꼴에서 가져오므로 메모에 여러 언어를 섞어 써도 보인다.
// ImGui로 그리는 도중에는 부르지 않는다.
ImFont* FontFor(Language language);

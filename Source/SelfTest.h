#pragma once
#import "GameView.h"

// Tests/selftest.js를 지정한 게임들에서 차례로 실행하고, 결과를 출력한 뒤 앱을 종료한다.
void RunSelfTest(GameView* game, NSURL* gamesDirectory, NSArray<NSString*>* gameNames);

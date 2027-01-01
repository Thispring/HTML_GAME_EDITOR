#pragma once
#import "GameView.h"

// 실행할 수 있는 검증 이름: 시험용 게임의 시간 제어와, 서버·메모 기능(import-memo).
NSArray<NSString*>* SelfTestNames(void);

// 검증 하나를 실행하고 결과를 출력한 뒤 앱을 종료한다.
void RunSelfTest(GameView* game, NSURL* gamesDirectory, NSString* name);

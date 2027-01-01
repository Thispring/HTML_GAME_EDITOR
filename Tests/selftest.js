// 앱의 --selftest가 비동기 함수 본문으로 실행한다. 인자: game, mode
const clock = window.__editorClock;
const state = () => window.testState();
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const near = (a, b, tolerance) => Math.abs(a - b) <= tolerance;

if (mode === "replay") {
  await clock.step(299);
  return { checks: [], final: JSON.stringify({ frame: clock.frame, ...state() }) };
}

// 게임의 타이머는 에디터가 제어하므로, 실제 시간은 제어받지 않는 iframe에서 잰다.
const real = document.body.appendChild(document.createElement("iframe"));
real.style.display = "none";
const sleep = (ms) => new Promise((resolve) => real.contentWindow.setTimeout(resolve, ms));
const realNow = () => real.contentWindow.performance.now();

const checks = [];
const check = (name, ok, detail) => checks.push({ name, ok: Boolean(ok), detail: String(detail) });

// 모듈과 fetch로 불러오는 게임은 실제 시간이 조금 지나야 준비된다
for (let i = 0; i < 40 && !window.testState; i++) await sleep(50);

// 1. 정지된 상태로 열린다
const initial = state();
check("첫 프레임에서 정지", clock.frame === 1 && !clock.playing, `frame=${clock.frame}`);
await sleep(700);
check("정지 중 상태 유지", clock.frame === 1 && same(initial, state()), JSON.stringify(state()));

// 2. 한 프레임씩 진행한다
await clock.step();
check("한 프레임 진행", clock.frame === 2 && near(clock.time, 2000 / 60, 0.001), `time=${clock.time.toFixed(2)}ms`);

if (game === "canvas-dodge") {
  check("적이 1/60초만큼 이동", near(state().enemyY[0] - initial.enemyY[0], 150 / 60, 0.001),
    (state().enemyY[0] - initial.enemyY[0]).toFixed(3));
  const pixels = document.getElementById("game").toDataURL();
  await sleep(300);
  check("정지 중 그림 유지", pixels === document.getElementById("game").toDataURL(), "toDataURL 비교");

  const key = (type) => document.body.dispatchEvent(
    new KeyboardEvent(type, { key: "ArrowRight", bubbles: true, cancelable: true }));
  key("keydown");
  await clock.step(5);
  check("정지 중 키 입력 차단", state().playerX === initial.playerX, `playerX=${state().playerX}`);

  clock.play();
  key("keydown");
  await sleep(200);
  key("keyup");
  clock.pause();
  check("재생 중 키 입력 전달", state().playerX > initial.playerX, `playerX=${state().playerX.toFixed(1)}`);

  const before = state().spawned;
  const spawnedAt = Math.floor(clock.time / 1000);
  await clock.step(120);
  check("setInterval이 게임 시간을 따름", state().spawned - before === Math.floor(clock.time / 1000) - spawnedAt,
    `2초 동안 ${state().spawned - before}개`);
  check("Date가 게임 시간을 따름", near(state().elapsed, clock.time, 2), `${state().elapsed}ms / ${clock.time.toFixed(0)}ms`);

  const audio = new AudioContext();
  await sleep(300);
  const pausedState = audio.state;
  clock.play();
  await sleep(500);
  const playingState = audio.state;
  clock.pause();
  await sleep(300);
  check("소리가 함께 정지, 재생", pausedState === "suspended" && playingState === "running" && audio.state === "suspended",
    `${pausedState} → ${playingState} → ${audio.state}`);
  await audio.close();
} else if (game === "module-catch") {
  check("ES 모듈과 fetch로 불러와 진행", near(state().x - initial.x, 2, 0.001) && near(state().y - initial.y, 1.5, 0.001),
    JSON.stringify(state()));
} else {
  await clock.step(58); // 60프레임 = 1초
  check("CSS 이동이 게임 시간을 따름", near(state().targetX[0], 200, 4), `x=${state().targetX[0].toFixed(1)} (예상 200)`);

  // 트랜지션: 클릭하면 0.5초 동안 색이 바뀐다
  document.querySelector(".target").classList.add("hit");
  await clock.step(15);
  const halfway = state().colors[0];
  await sleep(700);
  check("트랜지션도 정지", halfway === state().colors[0] && halfway !== "rgb(255, 184, 77)" && halfway !== "rgb(93, 211, 158)", halfway);
  await clock.step(20);
  check("트랜지션 완료 이벤트", state().transitionsEnded === 1 && state().colors[0] === "rgb(93, 211, 158)", state().colors[0]);

  // 첫 원(명중 처리)은 3초, 두 번째 원은 4초에 끝난다
  await clock.step(250 - clock.frame);
  check("animationend 이벤트", state().missed === 1, `missed=${state().missed}, spawned=${state().spawned}`);
}

// 3. 실제 시간과 같은 속도로 재생하고, 다시 정지한다
const startFrame = clock.frame;
const startReal = realNow();
clock.play();
await sleep(2000);
clock.pause();
const fps = (clock.frame - startFrame) / ((realNow() - startReal) / 1000);
check("재생 속도", near(fps, 60, 3), `${fps.toFixed(1)}fps`);
const stopped = state();
const stoppedFrame = clock.frame;
await sleep(500);
check("재생 후 다시 정지", clock.frame === stoppedFrame && same(stopped, state()), `frame=${stoppedFrame}`);

return { checks };

// 게임 코드보다 먼저 실행되어 게임이 보는 시간을 에디터가 관리하게 만든다.
// 게임 시간은 step()이 호출될 때만 1/60초씩 흐른다.
(() => {
  "use strict";

  const DT = 1000 / 60;
  const MAX_CATCH_UP = 5; // 화면이 오래 멈췄다 돌아올 때 한 번에 따라잡을 최대 프레임 수

  const realRAF = window.requestAnimationFrame.bind(window);
  const RealDate = window.Date;
  const epoch = RealDate.now();

  let now = 0;
  let frame = 0;
  let playing = false;
  let nextId = 1;

  const post = (message) => {
    window.webkit?.messageHandlers?.editor?.postMessage(message);
  };
  const postState = () => post({ type: "state", frame, time: now, playing });

  // 콜백 하나의 오류가 프레임 전체를 중단시키지 않게 한다.
  const invoke = (fn, args) => {
    try {
      fn.apply(window, args);
    } catch (error) {
      reportError(error);
    }
  };

  // --- 시계 ---------------------------------------------------------------
  performance.now = () => now;

  const dateNow = () => Math.floor(epoch + now);
  window.Date = new Proxy(RealDate, {
    construct: (target, args, newTarget) =>
      Reflect.construct(target, args.length ? args : [dateNow()], newTarget),
    apply: () => new RealDate(dateNow()).toString(),
    get: (target, key) => (key === "now" ? dateNow : Reflect.get(target, key)),
  });
  RealDate.prototype.constructor = window.Date;

  // --- requestAnimationFrame ----------------------------------------------
  let frameCallbacks = new Map();
  let runningCallbacks = new Map();

  window.requestAnimationFrame = (callback) => {
    const id = nextId++;
    frameCallbacks.set(id, callback);
    return id;
  };
  window.cancelAnimationFrame = (id) => {
    frameCallbacks.delete(id);
    runningCallbacks.delete(id);
  };

  const runFrameCallbacks = () => {
    runningCallbacks = frameCallbacks;
    frameCallbacks = new Map();
    for (const callback of runningCallbacks.values()) invoke(callback, [now]);
    runningCallbacks = new Map();
  };

  // --- setTimeout / setInterval -------------------------------------------
  const timers = new Map();

  const addTimer = (handler, delay, args, repeat) => {
    const id = nextId++;
    // 0ms 타이머가 한 프레임 안에서 무한 반복되지 않도록 최소 1ms로 둔다.
    const ms = Math.max(1, Number(delay) || 0);
    const fn = typeof handler === "function" ? handler : () => (0, eval)(String(handler));
    timers.set(id, { id, fn, args, due: now + ms, interval: repeat ? Math.max(4, ms) : 0 });
    return id;
  };
  window.setTimeout = (handler, delay, ...args) => addTimer(handler, delay, args, false);
  window.setInterval = (handler, delay, ...args) => addTimer(handler, delay, args, true);
  window.clearTimeout = window.clearInterval = (id) => {
    timers.delete(id);
  };

  const runTimers = (until) => {
    for (;;) {
      let next = null;
      for (const timer of timers.values()) {
        if (timer.due <= until && (!next || timer.due < next.due)) next = timer;
      }
      if (!next) return;
      now = Math.max(now, next.due);
      if (next.interval) next.due += next.interval;
      else timers.delete(next.id);
      invoke(next.fn, next.args);
    }
  };

  // --- CSS 애니메이션, 트랜지션, Web Animations ----------------------------
  const realPlay = Animation.prototype.play;
  const realPause = Animation.prototype.pause;
  const known = new WeakSet();
  const pausedByGame = new WeakSet();

  Animation.prototype.play = function () {
    pausedByGame.delete(this);
    return realPlay.call(this);
  };
  Animation.prototype.pause = function () {
    pausedByGame.add(this);
    return realPause.call(this);
  };

  const isCSSDriven = (animation) =>
    animation instanceof CSSAnimation || animation instanceof CSSTransition;

  const isPausedByGame = (animation) => {
    if (pausedByGame.has(animation)) return true;
    if (!(animation instanceof CSSAnimation) || !animation.effect?.target) return false;
    const style = getComputedStyle(animation.effect.target, animation.effect.pseudoElement);
    const index = style.animationName.split(", ").indexOf(animation.animationName);
    const states = style.animationPlayState.split(", ");
    return index >= 0 && states[index % states.length] === "paused";
  };

  // 브라우저가 스스로 진행시키는 애니메이션을 찾아 멈추고, 이후에는 step()만 진행시킨다.
  const holdAnimations = () => {
    const animations = document.getAnimations();
    for (const animation of animations) {
      const isNew = !known.has(animation);
      known.add(animation);
      if (animation.playState !== "running") continue;
      const time = isNew && isCSSDriven(animation) ? 0 : animation.currentTime;
      realPause.call(animation);
      animation.currentTime = time;
    }
    return animations;
  };

  const advanceAnimations = () => {
    for (const animation of holdAnimations()) {
      if (animation.playState !== "paused" || isPausedByGame(animation)) continue;
      const rate = animation.playbackRate;
      const time = (animation.currentTime ?? 0) + DT * rate;
      const end = animation.effect?.getComputedTiming().endTime ?? Infinity;
      const finished = rate > 0 ? time >= end : rate < 0 && time <= 0;
      // finish()를 써야 animationend, transitionend 이벤트가 발생한다.
      if (finished && Number.isFinite(end)) animation.finish();
      else animation.currentTime = time;
    }
  };

  // --- 소리 ---------------------------------------------------------------
  const audioContexts = new Set();
  const heldMedia = new Set();

  if (window.AudioContext) {
    window.AudioContext = new Proxy(window.AudioContext, {
      construct(target, args, newTarget) {
        const context = Reflect.construct(target, args, newTarget);
        audioContexts.add(context);
        if (!playing) context.suspend();
        return context;
      },
    });
  }
  const realMediaPlay = HTMLMediaElement.prototype.play;
  const realMediaPause = HTMLMediaElement.prototype.pause;
  const activeMedia = new Set();
  HTMLMediaElement.prototype.play = function () {
    activeMedia.add(this);
    if (playing) return realMediaPlay.call(this);
    heldMedia.add(this);
    return Promise.resolve();
  };
  HTMLMediaElement.prototype.pause = function () {
    activeMedia.delete(this);
    heldMedia.delete(this);
    return realMediaPause.call(this);
  };

  const holdAudio = () => {
    for (const context of audioContexts) if (context.state !== "closed") context.suspend();
    for (const media of activeMedia) {
      if (media.ended) activeMedia.delete(media);
      else if (!media.paused) {
        heldMedia.add(media);
        realMediaPause.call(media);
      }
    }
  };
  const releaseAudio = () => {
    for (const context of audioContexts) if (context.state !== "closed") context.resume();
    for (const media of heldMedia) realMediaPlay.call(media).catch(() => {});
    heldMedia.clear();
  };

  // --- 대상 선택 -----------------------------------------------------------
  // 코드에서 요소를 찾을 수 있도록 짧은 CSS 선택자를 만든다.
  const selectorFor = (element) => {
    const parts = [];
    for (let el = element; el && el !== document.body && parts.length < 4; el = el.parentElement) {
      if (el.id) {
        parts.unshift(`#${CSS.escape(el.id)}`);
        break;
      }
      let part = el.localName + [...el.classList].map((name) => `.${CSS.escape(name)}`).join("");
      const similar = [...(el.parentElement?.children ?? [])].filter((other) => other.localName === el.localName);
      if (similar.length > 1) part += `:nth-of-type(${similar.indexOf(el) + 1})`;
      parts.unshift(part);
    }
    return parts.join(" > ") || element.localName;
  };

  const describeElement = (element, x, y) => {
    const rect = element.getBoundingClientRect();
    const target = {
      selector: selectorFor(element),
      tag: element.localName,
      rect: [rect.x, rect.y, rect.width, rect.height],
    };
    if (element instanceof HTMLCanvasElement) {
      // 화면 크기와 그림 크기가 다를 수 있으므로 게임 코드가 쓰는 Canvas 좌표도 남긴다.
      target.canvasSize = [element.width, element.height];
      target.canvasPosition = [
        Math.round(((x - rect.x) * element.width) / rect.width),
        Math.round(((y - rect.y) * element.height) / rect.height),
      ];
      return target;
    }
    const text = element.innerText?.trim().replace(/\s+/g, " ").slice(0, 80);
    if (text) target.text = text;
    const style = getComputedStyle(element);
    target.styles = {
      color: style.color,
      "background-color": style.backgroundColor,
      "font-size": style.fontSize,
    };
    if (style.animationName !== "none") target.styles.animation = `${style.animationName} ${style.animationDuration}`;
    if (style.transitionDuration !== "0s") {
      target.styles.transition = `${style.transitionProperty} ${style.transitionDuration}`;
    }
    return target;
  };

  const pick = (x, y) => {
    const element = document.elementFromPoint(x, y);
    post({
      type: "pick", x, y, width: innerWidth, height: innerHeight, frame, time: now,
      target: element ? describeElement(element, x, y) : null,
    });
  };

  // --- 입력 ---------------------------------------------------------------
  // 정지 중에는 입력이 게임 상태를 바꾸지 못하게 막고, 클릭은 메모할 대상을 고르는 데 쓴다.
  // keyup, pointerup, mouseup, touchend는 키가 눌린 채로 남지 않도록 통과시킨다.
  const blockedWhilePaused = [
    "keydown", "keypress", "pointerdown", "pointermove", "mousedown", "mousemove",
    "click", "dblclick", "contextmenu", "wheel", "touchstart", "touchmove",
  ];
  for (const type of blockedWhilePaused) {
    window.addEventListener(type, (event) => {
      if (playing) return;
      if (type === "pointerdown" && event.button === 0) pick(event.clientX, event.clientY);
      event.stopImmediatePropagation();
      if (event.cancelable) event.preventDefault();
    }, { capture: true, passive: false });
  }

  // --- 진행 ---------------------------------------------------------------
  const advanceFrame = () => {
    const target = (frame + 1) * DT;
    runTimers(target);
    now = target;
    frame += 1;
    advanceAnimations();
    runFrameCallbacks();
    holdAnimations();
  };

  let lastReal = null;
  let pending = 0;
  const tick = (realNow) => {
    if (playing) {
      if (lastReal !== null) pending += realNow - lastReal;
      lastReal = realNow;
      pending = Math.min(pending, DT * MAX_CATCH_UP);
      // 화면 주사율이 아닌 실제 시간을 기준으로 진행한다. 1ms 여유는 60Hz에서의 떨림을 막는다.
      let advanced = false;
      while (pending >= DT - 1) {
        pending -= DT;
        advanceFrame();
        advanced = true;
      }
      if (advanced) postState();
    } else {
      holdAnimations();
    }
    realRAF(tick);
  };

  const clock = {
    get frame() { return frame; },
    get time() { return now; },
    get playing() { return playing; },
    play() {
      if (playing) return;
      playing = true;
      lastReal = null;
      pending = 0;
      releaseAudio();
      postState();
    },
    pause() {
      if (!playing) return;
      playing = false;
      holdAudio();
      postState();
    },
    pick,
    // 애니메이션 이벤트가 프레임 사이에 전달되도록 실제 화면 갱신마다 한 프레임씩 진행한다.
    async step(count = 1) {
      clock.pause();
      for (let i = 0; i < count; i++) {
        await new Promise(realRAF);
        if (playing) return;
        advanceFrame();
      }
      postState();
    },
  };
  Object.defineProperty(window, "__editorClock", { value: Object.freeze(clock) });

  // --- 시작 ---------------------------------------------------------------
  window.addEventListener("error", (event) => {
    if (event.message) {
      post({ type: "error", message: `${event.message} (${event.filename}:${event.lineno})` });
    }
  });
  window.addEventListener("unhandledrejection", (event) => {
    post({ type: "error", message: `Unhandled rejection: ${event.reason}` });
  });
  // 대부분의 게임은 첫 프레임에서야 화면을 그리므로, 로딩이 끝나면 한 프레임만 진행하고 멈춘다.
  window.addEventListener("load", () => {
    clock.step().then(() => post({ type: "ready" }));
  });
  realRAF(tick);
})();

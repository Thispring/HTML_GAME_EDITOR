// 시험용 CSS 게임: 가로로 지나가는 원을 클릭한다.
// 이동은 CSS 애니메이션, 색 변화는 트랜지션, 등장은 setInterval로 처리한다.
const SPAWN_INTERVAL = 1000; // 밀리초

const field = document.getElementById("field");
const scoreLabel = document.getElementById("score");
let spawned = 0;
let hit = 0;
let missed = 0;
let transitionsEnded = 0;

function updateScore() {
  scoreLabel.textContent = `명중 ${hit} / 놓침 ${missed}`;
}

function spawnTarget() {
  const target = document.createElement("button");
  target.className = "target";
  target.style.top = `${80 + (spawned * 110) % 330}px`;
  spawned += 1;
  target.addEventListener("click", () => {
    target.classList.add("hit");
    hit += 1;
    updateScore();
  });
  target.addEventListener("animationend", () => {
    if (!target.classList.contains("hit")) missed += 1;
    target.remove();
    updateScore();
  });
  target.addEventListener("transitionend", () => (transitionsEnded += 1));
  field.append(target);
}
setInterval(spawnTarget, SPAWN_INTERVAL);
spawnTarget();

// 자동 검증용
window.testState = () => ({
  targetX: [...document.querySelectorAll(".target")].map(
    (t) => t.getBoundingClientRect().x - field.getBoundingClientRect().x),
  colors: [...document.querySelectorAll(".target")].map((t) => getComputedStyle(t).backgroundColor),
  spawned, hit, missed, transitionsEnded,
});

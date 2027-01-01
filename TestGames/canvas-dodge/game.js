// 시험용 Canvas 게임: 좌우 방향키로 떨어지는 블록을 피한다.
// requestAnimationFrame, setInterval, Date를 모두 사용한다.
const PLAYER_SPEED = 260; // 초당 픽셀
const ENEMY_SPEED = 150;
const SPAWN_INTERVAL = 1000; // 밀리초

const canvas = document.getElementById("game");
const ctx = canvas.getContext("2d");

const keys = {};
const player = { x: 300, y: 430, w: 40, h: 24 };
let enemies = [];
let spawned = 0;
let hits = 0;
let last = performance.now();
const startedAt = Date.now();

addEventListener("keydown", (e) => (keys[e.key] = true));
addEventListener("keyup", (e) => (keys[e.key] = false));

function spawnEnemy() {
  enemies.push({ x: (spawned * 173) % 600, y: -40, w: 40, h: 40 });
  spawned += 1;
}
setInterval(spawnEnemy, SPAWN_INTERVAL);
spawnEnemy();

function update(dt) {
  if (keys.ArrowLeft) player.x -= PLAYER_SPEED * dt;
  if (keys.ArrowRight) player.x += PLAYER_SPEED * dt;
  player.x = Math.max(0, Math.min(canvas.width - player.w, player.x));

  for (const enemy of enemies) {
    enemy.y += ENEMY_SPEED * dt;
    const overlaps = enemy.x < player.x + player.w && enemy.x + enemy.w > player.x &&
      enemy.y < player.y + player.h && enemy.y + enemy.h > player.y;
    if (overlaps) {
      hits += 1;
      enemy.y = canvas.height + 1;
    }
  }
  enemies = enemies.filter((enemy) => enemy.y <= canvas.height);
}

function draw() {
  ctx.fillStyle = "#1b2030";
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.fillStyle = "#ff6b6b";
  for (const enemy of enemies) ctx.fillRect(enemy.x, enemy.y, enemy.w, enemy.h);
  ctx.fillStyle = "#5ec8ff";
  ctx.fillRect(player.x, player.y, player.w, player.h);
  ctx.fillStyle = "#ffffff";
  ctx.font = "18px sans-serif";
  ctx.fillText(`시간 ${((Date.now() - startedAt) / 1000).toFixed(1)}초`, 16, 28);
  ctx.fillText(`충돌 ${hits}`, 16, 52);
}

function loop(time) {
  update((time - last) / 1000);
  last = time;
  draw();
  requestAnimationFrame(loop);
}
requestAnimationFrame(loop);

// 자동 검증용
window.testState = () => ({
  playerX: player.x, enemyY: enemies.map((e) => e.y), spawned, hits, elapsed: Date.now() - startedAt,
});

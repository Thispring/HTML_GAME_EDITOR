// 시험용 모듈 게임: ES 모듈과 fetch를 쓰므로 로컬 서버 없이는 실행되지 않는다.
import { moveBall } from "./ball.js";

const ctx = document.getElementById("game").getContext("2d");
const level = await (await fetch("level.json")).json();
const ball = { ...level.ball };
let last = performance.now();

function loop(time) {
  moveBall(ball, (time - last) / 1000, ctx.canvas);
  last = time;
  ctx.fillStyle = "#2a2140";
  ctx.fillRect(0, 0, ctx.canvas.width, ctx.canvas.height);
  ctx.fillStyle = "#c792ea";
  ctx.beginPath();
  ctx.arc(ball.x, ball.y, ball.radius, 0, Math.PI * 2);
  ctx.fill();
  requestAnimationFrame(loop);
}
requestAnimationFrame(loop);

// 자동 검증용
window.testState = () => ({ x: ball.x, y: ball.y });

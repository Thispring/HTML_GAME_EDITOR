export function moveBall(ball, dt, bounds) {
  ball.x += ball.vx * dt;
  ball.y += ball.vy * dt;
  if (ball.x < ball.radius || ball.x > bounds.width - ball.radius) ball.vx *= -1;
  if (ball.y < ball.radius || ball.y > bounds.height - ball.radius) ball.vy *= -1;
}

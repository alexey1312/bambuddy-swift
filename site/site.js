// Prints the word on the first screen. After the start it stands at 46 percent, like the vase on the phone.
// The scroll prints the rest before the word goes behind the bar. Without this script, or with Reduce Motion, the word stays at 46 percent.
const word = document.querySelector(".word");
const still = matchMedia("(prefers-reduced-motion: reduce)");
const bottom = 58;
const height = 258;
const start = 0.46;
let arrived = 0;

const show = (progress, side) => {
  word.style.setProperty("--level", `${bottom - height * progress}px`);
  word.style.setProperty("--head", `${side}px`);
  word.style.setProperty("--turn", `${progress * 1440}deg`);
};

const draw = () => {
  if (still.matches) return show(start, 1030);
  const scrolled = Math.min(1, Math.max(0, scrollY / (word.clientHeight * 0.45)));
  const progress = arrived * start + scrolled * (1 - arrived * start);
  // The head goes from side to side and stands on the right at the end of each part.
  const way = scrolled > 0 ? scrolled * 2 : arrived * 3;
  const side = 515 + 515 * Math.cos(Math.PI * (way - (scrolled > 0 ? 0 : 1)));
  show(progress, side);
};

const sweep = parseFloat(getComputedStyle(document.documentElement).getPropertyValue("--sweep")) || 1300;
const enter = (now, first = now) => {
  const part = Math.min(1, (now - first) / sweep);
  arrived = 1 - (1 - part) ** 3;
  draw();
  if (part < 1) requestAnimationFrame((next) => enter(next, first));
};

if (still.matches) {
  arrived = 1;
  draw();
} else {
  requestAnimationFrame((now) => enter(now));
}
addEventListener("scroll", () => requestAnimationFrame(draw), { passive: true });

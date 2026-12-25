const root = document.documentElement;
const reduced = matchMedia("(prefers-reduced-motion: reduce)");
const paper = matchMedia("print");
const word = document.querySelector(".word");
const spools = document.querySelector(".spools");
const gantry = word.querySelector(".gantry");
const head = word.querySelector(".head");
const fan = word.querySelector(".blades");
const heat = word.querySelector(".heat");
const feed = word.querySelector(".feed");
const marks = feed.querySelector("use");
const level = word.querySelector("#printed .level");
const pass = word.querySelector(".pass");
const oldStrand = word.querySelector("#old-strand");
const palette = getComputedStyle(root);
const sweep = parseFloat(palette.getPropertyValue("--sweep"));
let accent = palette.getPropertyValue("--accent");
let frame = 0;

// Each pass prints a band of strands. The last band matches the phone at 46%.
const bands = [58, 18, -9, -36, -61];
const right = 1030;
const remaining = 200 + bands.at(-1);
let extension = 0;
let scrollRange = word.clientHeight * .45;

// The scroll finishes the word in two passes before it goes behind the bar.
function followScroll() {
  const progress = root.classList.contains("motion") && scrollRange
    ? Math.min(1, Math.max(0, scrollY / scrollRange)) : 0;
  if (extension === remaining * progress) return;
  extension = remaining * progress;
  const x = right * (1 + Math.cos(2 * Math.PI * progress)) / 2;
  word.style.setProperty("--level", `${bands.at(-1) - extension}px`);
  word.style.setProperty("--head", `${x}px`);
  word.style.setProperty("--turn", `${720 * progress}deg`);
}

function park() {
  cancelAnimationFrame(frame);
  word.classList.remove("printing", "changing");
  for (const part of [gantry, head, level, pass, fan, heat, feed, marks]) {
    part.removeAttribute("style");
  }
}

function ease(t) {
  return t * t * (3 - 2 * t);
}

function printWord(change) {
  park();
  word.classList.add("printing");
  word.classList.toggle("changing", change);
  const start = performance.now();
  const rewind = change ? 150 : 0;

  function draw(now) {
    const elapsed = Math.max(0, now - start);
    const progress = Math.max(0, elapsed - rewind) / sweep;
    if (progress >= 1) return park();

    const position = progress * (bands.length - 1);
    const index = Math.floor(position);
    const phase = position - index;
    const extra = extension / (bands.length - 1);
    const base = bands[index] - extra * index;
    const top = bands[index + 1] - extra * (index + 1);

    // Lift the nozzle at each turn. Let the rail settle as the head starts to move.
    const lift = Math.min(1, phase / .2);
    const travel = Math.max(0, (phase - .2) / .8);
    const settle = Math.max(0, 1 - travel * 5);
    const distance = ease(travel);
    const reverse = index % 2 === 0;
    const x = right * (reverse ? 1 - distance : distance);
    const drop = elapsed < rewind ? (base - bands.at(-1) + extension) * (1 - ease(elapsed / rewind)) : 0;
    const y = base + (top - base) * lift - drop - 2 * Math.sin(Math.PI * settle);

    // The first rectangle keeps the finished bands. The second follows the nozzle.
    level.style.transform = `translateY(${base}px)`;
    pass.style.transform = `translate(${reverse ? x : x - 1160}px, ${top}px)`;
    gantry.style.transform = `translateY(${y}px)`;
    head.style.transform = `translateX(${x}px)`;
    fan.style.transform = `rotate(${1080 * ease(elapsed / (sweep + rewind))}deg)`;
    feed.style.transform = `skewX(${(x / right - .5) * 32}deg)`;
    marks.style.strokeDashoffset = -elapsed * .12;
    heat.style.opacity = .25 + .75 * Math.sin(Math.PI * travel);
    frame = requestAnimationFrame(draw);
  }

  draw(start);
}

spools.addEventListener("change", () => {
  oldStrand.style.setProperty("--accent", accent);
  accent = palette.getPropertyValue("--accent");
  if (!root.classList.contains("motion")) return;
  spools.classList.add("changed");
  if (word.getBoundingClientRect().bottom > 60) printWord(true);
});

matchMedia("(prefers-color-scheme: dark)").addEventListener("change", () => {
  accent = palette.getPropertyValue("--accent");
});

// The first visible edge puts an effect at its first frame. The effect starts when enough of it is visible.
const observer = new IntersectionObserver(entries => {
  for (const entry of entries) {
    if (!entry.isIntersecting) continue;
    const enough = entry.intersectionRatio >= .35;
    if (enough) observer.unobserve(entry.target);
    if (root.classList.contains("motion")) entry.target.classList.add("run");
    entry.target.classList.toggle("waiting", !enough);
  }
}, { threshold: [0, .35] });

function setMotion() {
  const enabled = !reduced.matches && !paper.matches && !document.hidden;
  root.classList.toggle("motion", enabled);
  followScroll();
  if (!enabled) {
    park();
    spools.classList.remove("changed");
    document.querySelectorAll(".run").forEach(item => item.classList.remove("run", "waiting"));
  }
}

reduced.addEventListener("change", setMotion);
paper.addEventListener("change", setMotion);
document.addEventListener("visibilitychange", setMotion);
addEventListener("scroll", followScroll, { passive: true });
addEventListener("resize", () => {
  scrollRange = word.clientHeight * .45;
  followScroll();
});
setMotion();
document.querySelectorAll(".route, .shelf .phone, .window").forEach(item => observer.observe(item));
if (root.classList.contains("motion") && !location.hash && scrollY === 0) printWord(false);

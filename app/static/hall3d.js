// 3D view of the hall (Three.js). It reads the seats from the seat map on the page,
// so the database only needs the row and the number of a seat.
import * as THREE from 'three';
import { RoundedBoxGeometry } from './vendor/RoundedBoxGeometry.js';

const view = document.getElementById('view3d');
const message = view.querySelector('p');
const form = document.getElementById('booking');
const boxes = [...form.querySelectorAll('.seat input')];
const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;

// Sizes in metres. These are typical values: the database stores no sizes.
const SEAT = 0.62, ROW = 1.15, RISE = 0.3, EYE = 1.2;
const seats = boxes.map(box => ({
  box, row: +box.dataset.row, no: +box.dataset.no,
  state: box.closest('.seat').classList.contains('mine') ? 'mine'
    : box.closest('.seat').classList.contains('taken') ? 'taken' : 'free',
}));
const rows = Math.max(...seats.map(s => s.row)), cols = Math.max(...seats.map(s => s.no));
for (const s of seats) {
  s.pos = new THREE.Vector3((s.no - (cols + 1) / 2) * SEAT, (s.row - 1) * RISE, (s.row - 1) * ROW);
}
const width = cols * SEAT + 3.4, screenW = Math.max(6, width * 0.82), screenH = screenW / 2.2;
const screenZ = -Math.max(4, screenW * 0.6), screenY = 1.3 + screenH / 2;
const back = (rows - 1) * ROW + 2.2;
const height = Math.max(screenY + screenH / 2 + 0.9, (rows - 1) * RISE + 3.4);

const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
renderer.toneMapping = THREE.ACESFilmicToneMapping;
const scene = new THREE.Scene();
scene.background = new THREE.Color('#0b0908');
const camera = new THREE.PerspectiveCamera(60, 1.6, 0.05, 100);

const material = (color, roughness = 0.9, extra = {}) => new THREE.MeshStandardMaterial({ color, roughness, ...extra });
const glow = color => new THREE.MeshBasicMaterial({ color, toneMapped: false });
function add(geometry, mat, x, y, z) {
  const mesh = new THREE.Mesh(geometry, mat);
  mesh.position.set(x, y, z);
  scene.add(mesh);
  return mesh;
}
const box = (w, h, d, mat, x, y, z) => add(new THREE.BoxGeometry(w, h, d), mat, x, y, z);

function buildRoom() {
  const depth = back - screenZ + 0.4, middle = (back + screenZ - 0.4) / 2;
  const wall = material('#2b2320'), panel = material('#3a2d26', 0.8), carpet = material('#2a211d', 1);
  box(width, 0.1, depth, carpet, 0, -0.05, middle);
  box(width, 0.1, depth, material('#15110f'), 0, height, middle);
  box(width, height, 0.1, wall, 0, height / 2, back);
  box(width, height, 0.1, material('#0f0c0b'), 0, height / 2, screenZ - 0.4);
  for (let r = 1; r < rows; r++) {
    const top = r * RISE, from = r * ROW - 0.45;
    box(width, top, back - from, carpet, 0, top / 2, (back + from) / 2);
    for (const side of [-1, 1]) box(0.9, 0.025, 0.03, glow('#c97a12'), side * (width / 2 - 0.75), top - 0.03, from - 0.01);
  }
  for (const side of [-1, 1]) {
    box(0.1, height, depth, wall, side * width / 2, height / 2, middle);
    for (let z = screenZ + 1.6; z < back - 0.6; z += 2.3) {
      const floor = Math.max(0, z / ROW) * RISE;
      box(0.1, 1.9, 1.7, panel, side * (width / 2 - 0.08), floor + 1.75, z);
      box(0.05, 1.5, 0.05, glow('#e08e1b'), side * (width / 2 - 0.09), floor + 1.75, z + 1.15);
    }
    // Curtains beside the screen
    const cloth = material('#5b1a17', 0.95);
    for (let i = 0; i < 6; i++) {
      add(new THREE.CylinderGeometry(0.13, 0.15, height - 0.1, 10), cloth, side * (screenW / 2 + 0.3 + i * 0.2), height / 2, screenZ - 0.12 + (i % 2) * 0.07);
    }
  }
  box(screenW + 0.24, screenH + 0.24, 0.06, material('#050404'), 0, screenY, screenZ - 0.06);
  scene.add(new THREE.HemisphereLight('#ffdcb8', '#2a1c14', 0.75));
  const front = new THREE.PointLight('#dfe8ff', 55, 0, 1.7);
  front.position.set(0, screenY, screenZ + 1.6);
  const warm = new THREE.PointLight('#ffb45e', 22, 0, 1.8);
  warm.position.set(0, height - 0.5, back * 0.6);
  scene.add(front, warm);
  buildProjector();
}

// The projector hangs from the ceiling. Its beam goes from the lens to the corners of the screen.
function buildProjector() {
  const spot = new THREE.Vector3(0, height - 0.85, back * 0.5);
  const body = material('#6a625b', 0.45, { metalness: 0.3 }), dark = material('#1b1816', 0.5);
  const projector = new THREE.Group();
  const part = (geometry, mat, x, y, z) => {
    const mesh = new THREE.Mesh(geometry, mat);
    mesh.position.set(x, y, z);
    projector.add(mesh);
    return mesh;
  };
  part(new RoundedBoxGeometry(0.85, 0.36, 1, 3, 0.05), body, 0, 0, 0);
  for (let k = 0; k < 5; k++) part(new THREE.BoxGeometry(0.36, 0.02, 0.02), dark, -0.16, -0.1 + k * 0.05, 0.5);
  part(new THREE.BoxGeometry(0.05, 0.05, 0.02), glow('#5dff8f'), 0.28, 0.07, 0.5);
  part(new THREE.BoxGeometry(0.05, 0.05, 0.02), glow('#f59e0b'), 0.28, -0.03, 0.5);
  part(new THREE.CylinderGeometry(0.15, 0.17, 0.3, 28), dark, 0, 0, -0.6).rotation.x = Math.PI / 2;
  part(new THREE.CircleGeometry(0.12, 28), glow('#fff6e0'), 0, 0, -0.755).rotation.y = Math.PI;
  projector.position.copy(spot);
  projector.lookAt(0, spot.y * 2 - screenY, spot.z * 2 - screenZ); // the lens looks at the screen
  scene.add(projector);
  box(0.07, 0.75, 0.07, dark, 0, height - 0.4, spot.z);
  box(0.5, 0.04, 0.5, dark, 0, height - 0.07, spot.z);
  const lamp = new THREE.PointLight('#ffe2b8', 0.6, 4);
  lamp.position.set(0.9, spot.y + 0.1, spot.z + 1.1);
  scene.add(lamp);

  const end = new THREE.Vector3(0, screenY, screenZ + 0.05);
  const lens = spot.clone().add(end.clone().sub(spot).normalize().multiplyScalar(0.76));
  const corners = [[-1, 1], [1, 1], [1, -1], [-1, -1]].map(([x, y]) => new THREE.Vector3(x * screenW / 2, screenY + y * screenH / 2, end.z));
  // Every vertex has its own brightness: strong at the lens, weak at the screen.
  const points = [], tones = [];
  corners.forEach((c, k) => {
    for (const [v, tone] of [[lens, 0.03], [c, 0.002], [corners[(k + 1) % 4], 0.002]]) {
      points.push(v.x, v.y, v.z);
      tones.push(tone, tone * 0.92, tone * 0.78);
    }
  });
  const soft = { transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, vertexColors: true };
  const geometry = (xyz, rgb) => new THREE.BufferGeometry()
    .setAttribute('position', new THREE.Float32BufferAttribute(xyz, 3))
    .setAttribute('color', new THREE.Float32BufferAttribute(rgb, 3));
  scene.add(new THREE.Mesh(geometry(points, tones), new THREE.MeshBasicMaterial({ ...soft, side: THREE.DoubleSide })));

  // Dust in the light
  const dust = [], shine = [], at = new THREE.Vector3();
  for (let k = 0; k < 190; k++) {
    const far = Math.sqrt(Math.random()) * 0.96 + 0.02;
    at.set((Math.random() - 0.5) * screenW, screenY + (Math.random() - 0.5) * screenH, end.z);
    at.lerpVectors(lens, at, far);
    dust.push(at.x, at.y, at.z);
    const tone = (1 - far * 0.75) * (0.08 + Math.random() * 0.3);
    shine.push(tone, tone * 0.92, tone * 0.78);
  }
  scene.add(new THREE.Points(geometry(dust, shine), new THREE.PointsMaterial({ ...soft, size: 0.016 })));
}

// The screen shows the poster of the film on a blurred background.
const canvas = Object.assign(document.createElement('canvas'), { width: 1408, height: 640 });
const picture = new THREE.CanvasTexture(canvas);
picture.colorSpace = THREE.SRGBColorSpace;
function paintScreen(image) {
  const c = canvas.getContext('2d'), w = canvas.width, h = canvas.height;
  c.fillStyle = '#2a211b';
  c.fillRect(0, 0, w, h);
  let left = w / 2, room = w - 160;
  if (image) {
    c.filter = 'blur(34px) brightness(.75)';
    const s = (w + 160) / image.width;
    c.drawImage(image, -80, (h - image.height * s) / 2, w + 160, image.height * s);
    c.filter = 'none';
    const ph = h - 90, pw = ph * image.width / image.height;
    c.drawImage(image, 110, 45, pw, ph);
    left = 110 + pw + 70;
    room = w - left - 70;
  }
  c.fillStyle = '#fff';
  c.textAlign = image ? 'left' : 'center';
  c.shadowColor = 'rgba(0,0,0,.6)';
  c.shadowBlur = 18;
  let size = 92, lines;
  do {
    c.font = `700 ${size}px "Golos Text", system-ui, sans-serif`;
    lines = [''];
    for (const word of view.dataset.title.split(' ')) {
      const longer = (lines.at(-1) + ' ' + word).trim();
      if (c.measureText(longer).width > room && lines.at(-1)) lines.push(word); else lines[lines.length - 1] = longer;
    }
    size -= 6;
  } while (size > 30 && (lines.length > 4 || lines.some(l => c.measureText(l).width > room)));
  lines.forEach((l, i) => c.fillText(l, left, h / 2 + (i - (lines.length - 1) / 2) * size * 1.2 + size * 0.35));
  c.shadowBlur = 0;
  picture.needsUpdate = true;
  draw();
}

const COLORS = { free: '#8a4b32', taken: '#1d1917', mine: '#7a5410', picked: '#f59e0b', hover: '#c9713f' };
const parts = [];
function buildSeats() {
  const leather = () => material('#ffffff', 0.55);
  const shapes = [
    [new RoundedBoxGeometry(0.5, 0.17, 0.5, 3, 0.06), leather(), 0, 0.45, 0.02, 0, true],
    [new RoundedBoxGeometry(0.5, 0.68, 0.14, 3, 0.06), leather(), 0, 0.78, 0.3, 0.16, true],
    [new RoundedBoxGeometry(0.07, 0.07, 0.46, 2, 0.025), material('#17120f', 0.5), SEAT / 2, 0.65, 0.04, 0, false],
    [new THREE.BoxGeometry(0.06, 0.42, 0.3), material('#17120f', 0.6), SEAT / 2, 0.42, 0.08, 0, false],
  ];
  const m = new THREE.Matrix4();
  for (const [geometry, mat, x, y, z, tilt, coloured] of shapes) {
    const mesh = new THREE.InstancedMesh(geometry, mat, seats.length);
    seats.forEach((s, i) => mesh.setMatrixAt(i, m.makeRotationX(tilt).setPosition(s.pos.x + x, s.pos.y + y, s.pos.z + z)));
    mesh.frustumCulled = false;
    scene.add(mesh);
    if (coloured) parts.push(mesh);
  }
}
let hovered = -1;
function paintSeats() {
  const c = new THREE.Color();
  seats.forEach((s, i) => {
    c.set(COLORS[s.box.checked ? 'picked' : s.state === 'free' && i === hovered ? 'hover' : s.state]);
    for (const mesh of parts) mesh.setColorAt(i, c);
  });
  for (const mesh of parts) mesh.instanceColor.needsUpdate = true;
}

// Camera: the whole hall, or the eyes of a person in the chosen seat.
let current = null, yaw = 0, pitch = 0, frame = 0;
const target = new THREE.Vector3(), up = new THREE.Vector3(0, 1, 0);
const overview = () => ({
  eye: new THREE.Vector3(width * 0.36, Math.min(height - 0.35, (rows - 1) * RISE + 2.7), back - 0.35),
  look: new THREE.Vector3(-width * 0.06, 0.9, screenZ * 0.35),
});
const fromSeat = s => ({ eye: s.pos.clone().add(new THREE.Vector3(0, EYE, 0.05)), look: new THREE.Vector3(0, screenY - 0.15, screenZ) });

function draw() {
  camera.lookAt(target);
  camera.rotateOnWorldAxis(up, yaw);
  camera.rotateX(pitch);
  renderer.render(scene, camera);
}
function fly(to, time = 1100) {
  cancelAnimationFrame(frame);
  const eye = camera.position.clone(), look = target.clone(), y0 = yaw, p0 = pitch, begin = performance.now();
  const step = now => {
    const k = calm ? 1 : Math.min(1, Math.max(0, now - begin) / time), e = k * k * (3 - 2 * k);
    camera.position.lerpVectors(eye, to.eye, e);
    target.lerpVectors(look, to.look, e);
    yaw = y0 * (1 - e);
    pitch = p0 * (1 - e);
    draw();
    if (k < 1) frame = requestAnimationFrame(step);
  };
  step(begin);
}
const facts = document.getElementById('facts3d'), switcher = document.getElementById('switch3d');
let last = null;
function show(seat) {
  current = seat;
  view.classList.toggle('overview', !seat);
  switcher.hidden = !last;
  switcher.textContent = seat ? 'Whole hall' : 'View from my seat';
  if (seat) {
    const metres = seat.pos.distanceTo(new THREE.Vector3(0, 0, screenZ));
    facts.textContent = `Row ${seat.row}, seat ${seat.no}: about ${Math.round(metres)} m from the screen. Drag to look around.`;
  } else {
    facts.textContent = 'Click a seat here or on the map to see the view from it.';
  }
  fly(seat ? fromSeat(seat) : overview());
}
switcher.addEventListener('click', () => show(current ? null : last));
document.getElementById('full3d').addEventListener('click', () => {
  if (document.fullscreenElement) document.exitFullscreen();
  else view.requestFullscreen?.().catch(() => {});
});
form.addEventListener('change', e => {
  const seat = seats.find(s => s.box === e.target);
  if (!seat) return;
  last = seat.box.checked ? seat : seats.find(s => s.box.checked) ?? null;
  paintSeats();
  show(last);
});

// Drag to look around. A click on a seat in the whole hall chooses it.
const ray = new THREE.Raycaster(), point = new THREE.Vector2();
function seatAt(e) {
  const r = renderer.domElement.getBoundingClientRect();
  point.set((e.clientX - r.left) / r.width * 2 - 1, 1 - (e.clientY - r.top) / r.height * 2);
  ray.setFromCamera(point, camera);
  return ray.intersectObjects(parts)[0]?.instanceId ?? -1;
}
let drag = null;
const surface = renderer.domElement;
surface.addEventListener('pointerdown', e => { drag = { x: e.clientX, y: e.clientY, moved: 0 }; surface.setPointerCapture(e.pointerId) });
surface.addEventListener('pointermove', e => {
  if (drag) {
    const dx = e.clientX - drag.x, dy = e.clientY - drag.y;
    drag = { x: e.clientX, y: e.clientY, moved: drag.moved + Math.abs(dx) + Math.abs(dy) };
    if (drag.moved < 5) return;
    cancelAnimationFrame(frame);
    yaw = THREE.MathUtils.clamp(yaw + dx * 0.005, -2.7, 2.7);
    pitch = THREE.MathUtils.clamp(pitch + dy * 0.004, -0.8, 1.1);
    draw();
  } else if (!current && e.pointerType === 'mouse') {
    const i = seatAt(e);
    if (i !== hovered) { hovered = i; surface.style.cursor = i >= 0 && !seats[i].box.disabled ? 'pointer' : ''; paintSeats(); draw() }
  }
});
surface.addEventListener('pointerup', e => {
  if (drag && drag.moved < 5 && !current) {
    const i = seatAt(e);
    if (i >= 0) seats[i].box.click();
  }
  drag = null;
});
surface.addEventListener('pointercancel', () => { drag = null });

buildRoom();
const onScreen = [0, 1].map(k => add(new THREE.PlaneGeometry(screenW, screenH),
  new THREE.MeshBasicMaterial({ map: picture, toneMapped: false, transparent: k === 1, opacity: 1 - k }), 0, screenY, screenZ + k * 0.01));
buildSeats();
paintSeats();
message.remove();
view.prepend(surface);
const begin = overview();
camera.position.copy(begin.eye).add(new THREE.Vector3(-width * 0.3, 0, -1.5));
target.copy(begin.look);
const sizes = new ResizeObserver(() => {
  const w = view.clientWidth, h = view.clientHeight;
  if (!w || !h) return;
  renderer.setSize(w, h, false);
  camera.aspect = w / h;
  camera.fov = w < h ? 78 : 60;
  camera.updateProjectionMatrix();
  draw();
});
sizes.observe(view);
paintScreen();
document.fonts?.ready.then(() => { if (!view.dataset.poster) paintScreen() });
if (view.dataset.poster) {
  const image = new Image();
  image.crossOrigin = 'anonymous';
  image.onload = () => paintScreen(image);
  image.src = view.dataset.poster.replace('/w500/', '/w780/');
}
// The screen plays a slow show: the title, then scenes from the film, each with a gentle zoom.
const slides = [picture], SLIDE = 5500, FADE = 1300;
function zoom(texture, share) {
  if (texture === picture) return;
  const ratio = texture.image.width / texture.image.height, wanted = screenW / screenH, k = 1 - 0.08 * share;
  texture.repeat.set(Math.min(1, wanted / ratio) * k, Math.min(1, ratio / wanted) * k);
  texture.offset.set((1 - texture.repeat.x) / 2, (1 - texture.repeat.y) / 2);
}
let slide = 0, since = 0, previous = 0, visible = true;
function play(now) {
  requestAnimationFrame(play);
  if (!visible || slides.length < 2 || now - previous < 32) return;
  since += Math.min(now - previous, 100); // a hidden page does not skip scenes
  previous = now;
  if (since >= SLIDE) { since -= SLIDE - FADE; slide = (slide + 1) % slides.length }
  const next = slides[(slide + 1) % slides.length], fade = Math.max(0, (since - (SLIDE - FADE)) / FADE);
  zoom(slides[slide], since / SLIDE);
  zoom(next, Math.max(0, since - (SLIDE - FADE)) / SLIDE);
  onScreen[0].material.map = slides[slide];
  onScreen[1].material.map = next;
  onScreen[1].material.opacity = fade;
  draw();
}
const loader = new THREE.TextureLoader().setCrossOrigin('anonymous');
const scenes = view.dataset.stills.split(' ').filter(Boolean).map(url => loader.loadAsync(url).catch(() => null));
Promise.all(scenes).then(textures => { // all together, so the best known scene stays first
  for (const texture of textures.filter(Boolean)) {
    texture.colorSpace = THREE.SRGBColorSpace;
    texture.anisotropy = renderer.capabilities.getMaxAnisotropy();
    slides.push(texture);
  }
  since = SLIDE - FADE - 1500;
  if (calm && slides[1]) { zoom(slides[1], 0); onScreen[0].material.map = slides[1]; draw() }
});
const watcher = new IntersectionObserver(entries => { visible = entries.at(-1).isIntersecting });
watcher.observe(view);
if (!calm) requestAnimationFrame(play);

// The browser may keep the chosen seats when the viewer comes back to this page.
last = seats.find(s => s.box.checked) ?? null;
show(last);
addEventListener('pageshow', () => { paintSeats(); draw() });

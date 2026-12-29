// Line chart of the dashboard. It reads the numbers, labels, unit and title from the data attributes of #days.
{
  const box = document.getElementById('days');
  const values = box.dataset.values.trim().split(' ').map(Number);
  const labels = box.dataset.labels.split(';').slice(0, values.length);
  const NS = 'http://www.w3.org/2000/svg', H = 260, L = 44, R = 14, T = 16, B = 30;
  const step = [10, 20, 50, 100, 200, 500, 1000].find(s => Math.max(...values) / s <= 5) ?? 5000;
  const top = Math.max(1, Math.ceil(Math.max(...values) / step)) * step;
  const tip = box.appendChild(Object.assign(document.createElement('div'), { className: 'tip', hidden: true }));
  const svg = box.appendChild(document.createElementNS(NS, 'svg'));
  svg.setAttribute('role', 'img');
  svg.setAttribute('tabindex', '0');
  svg.setAttribute('aria-label', box.dataset.title + '. Use the left and right arrow keys to read the values.');
  const make = (name, attributes, text) => {
    const el = svg.appendChild(document.createElementNS(NS, name));
    for (const key in attributes) el.setAttribute(key, attributes[key]);
    if (text != null) el.textContent = text;
    return el;
  };
  let X, Y, line, dot, active = -1;
  const show = i => {
    if (!line) return; // not drawn yet
    active = i;
    for (const el of [line, dot]) el.style.display = i < 0 ? 'none' : '';
    tip.hidden = i < 0;
    if (i < 0) return;
    line.setAttribute('x1', X(i));
    line.setAttribute('x2', X(i));
    dot.setAttribute('cx', X(i));
    dot.setAttribute('cy', Y(values[i]));
    tip.replaceChildren(Object.assign(document.createElement('b'), { textContent: values[i] + ' ' + box.dataset.unit }), labels[i]);
    tip.style.left = Math.min(Math.max(X(i), 62), box.clientWidth - 62) + 'px';
    tip.style.top = Y(values[i]) - 14 + 'px';
  };
  const draw = () => {
    const W = box.clientWidth;
    if (!W) return;
    svg.replaceChildren();
    svg.setAttribute('viewBox', `0 0 ${W} ${H}`);
    X = i => L + (values.length < 2 ? 0 : i * (W - L - R) / (values.length - 1));
    Y = v => H - B - v / top * (H - T - B);
    for (let v = 0; v <= top; v += step) {
      make('line', { x1: L, x2: W - R, y1: Y(v), y2: Y(v), class: 'grid-line' });
      make('text', { x: L - 10, y: Y(v) + 5, 'text-anchor': 'end' }, v);
    }
    const every = Math.ceil(values.length / Math.max(2, Math.floor((W - L) / 90)));
    labels.forEach((l, i) => { if (i % every === 0) make('text', { x: X(i), y: H - 6, 'text-anchor': i ? 'middle' : 'start' }, l.split(', ')[1]) });
    const path = values.map((v, i) => `${i ? 'L' : 'M'}${X(i)} ${Y(v)}`).join('');
    make('path', { d: `${path}L${X(values.length - 1)} ${Y(0)}L${X(0)} ${Y(0)}Z`, class: 'area' });
    make('path', { d: path, class: 'series' });
    line = make('line', { y1: T, y2: H - B, class: 'cross' });
    dot = make('circle', { r: 5, class: 'dot' });
    show(active);
  };
  svg.addEventListener('pointermove', e => {
    const x = e.clientX - box.getBoundingClientRect().left;
    show(Math.min(values.length - 1, Math.max(0, Math.round((x - L) / (box.clientWidth - L - R) * (values.length - 1)))));
  });
  svg.addEventListener('pointerleave', () => show(-1));
  svg.addEventListener('blur', () => show(-1));
  svg.addEventListener('keydown', e => {
    const move = { ArrowLeft: -1, ArrowRight: 1 }[e.key];
    if (move) { e.preventDefault(); show(Math.min(values.length - 1, Math.max(0, active + move))) }
  });
  const size = new ResizeObserver(draw);
  size.observe(box);
}

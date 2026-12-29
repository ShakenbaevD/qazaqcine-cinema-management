// Light and dark mode. The choice is remembered in this browser.
const root = document.documentElement, button = document.getElementById('theme');
const isDark = () => root.dataset.theme !== 'light';
const label = () => { button.textContent = isDark() ? 'Light mode' : 'Dark mode' };
button.addEventListener('click', () => {
  root.dataset.theme = isDark() ? 'light' : 'dark';
  try { localStorage.setItem('theme', root.dataset.theme) } catch (e) {}
  label();
});
label();

// Changing the genre applies the filter at once.
document.querySelector('.filters select')?.addEventListener('change', e => e.target.form.submit());

// Forms with data-confirm ask before they are sent.
const dialog = document.getElementById('confirm');
for (const form of document.querySelectorAll('form[data-confirm]')) {
  form.addEventListener('submit', e => {
    e.preventDefault();
    dialog.querySelector('h2').textContent = form.dataset.confirm;
    dialog.querySelector('p').textContent = form.dataset.text;
    dialog.querySelector('[value=yes]').textContent = form.dataset.yes;
    dialog.querySelector('[value=no]').textContent = form.dataset.no || 'Go back';
    dialog.returnValue = 'no';
    dialog.onclose = () => { if (dialog.returnValue === 'yes') form.submit() };
    dialog.showModal();
  });
}

// Seat map: list the selected seats and count the total.
const booking = document.getElementById('booking');
if (booking) {
  const list = document.getElementById('picked'), hint = list.innerHTML;
  const boxes = [...booking.querySelectorAll('.seat input:not(:disabled)')];
  const update = () => {
    const picked = boxes.filter(b => b.checked), full = picked.length >= +booking.dataset.max;
    const total = (picked.length * booking.dataset.price).toString().replace(/\B(?=(\d{3})+$)/g, ' ') + ' ₸';
    for (const b of boxes) b.disabled = full && !b.checked;
    if (picked.length) list.replaceChildren(...picked.map(b => Object.assign(document.createElement('li'), { textContent: b.dataset.name })));
    else list.innerHTML = hint;
    document.getElementById('total').textContent = total;
    const book = document.getElementById('book');
    if (book) book.disabled = !picked.length;
    booking.dataset.text = picked.map(b => b.dataset.name).join('; ') + '. Total: ' + total;
  };
  booking.addEventListener('change', update);
  addEventListener('pageshow', update);
}

// Each preview is also a plain link to a full-size, local screenshot.
const options = document.querySelectorAll('.chooser a');
const phone = document.querySelector('.phone');
const preview = document.querySelector('#preview');
const caption = document.querySelector('#caption');

function selectPreview(option) {
  options.forEach(link => link.removeAttribute('aria-current'));
  option.setAttribute('aria-current', 'true');
  phone.href = preview.src = option.href;
  preview.alt = option.dataset.alt;
  caption.textContent = option.dataset.description;
}

options.forEach((option, index) => {
  option.addEventListener('click', event => {
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    selectPreview(option);
  });
  option.addEventListener('keydown', event => {
    const forward = document.dir === 'rtl' ? -1 : 1;
    const delta = {ArrowLeft: -forward, ArrowRight: forward}[event.key];
    if (!delta) return;
    event.preventDefault();
    const next = options[(index + delta + options.length) % options.length];
    selectPreview(next);
    next.focus();
  });
});

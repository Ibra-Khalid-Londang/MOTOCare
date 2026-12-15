const phone = document.querySelector('#phone');
const devices = document.querySelector('#devices');
const narrow = matchMedia('(max-width: 960px)');
const options = devices.querySelectorAll('button');

function fitPhone() {
  const scale = Math.min(1, (innerHeight - 48) / phone.offsetHeight);
  phone.style.setProperty('--scale', scale);
}

function selectDevice(model) {
  phone.dataset.model = model;
  options.forEach(button => button.setAttribute('aria-pressed', button.dataset.model === model));
  fitPhone();
}

options.forEach(button => button.addEventListener('click', () => {
  selectDevice(button.dataset.model);
  if (narrow.matches) devices.open = false;
  try { localStorage.setItem('motocare.preview', phone.dataset.model); } catch {}
}));

let saved;
try { saved = localStorage.getItem('motocare.preview'); } catch {}
selectDevice(Array.from(options).some(b => b.dataset.model === saved) ? saved : 'pro');
devices.open = !narrow.matches;
narrow.addEventListener('change', () => devices.open = !narrow.matches);
window.addEventListener('resize', fitPhone);

function updateClock() {
  document.querySelector('.status time').textContent = new Date().toTimeString().slice(0, 5);
}
updateClock();
setInterval(updateClock, 10000);
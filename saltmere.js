// Inlined by tools/build.py, so a dropped connection cannot strand a
// separate loader dependency. Only the static host needs these helpers.
async function transfer(request) {
  for (const delay of [350, 1200]) {
    try {
      return await request();
    } catch (error) {
      // A disconnected fetch rejects with TypeError. A broken image
      // rejects decode() with EncodingError. Never retry game logic.
      if (!['TypeError', 'NetworkError', 'EncodingError'].includes(error.name)) throw error;
      await new Promise(resolve => setTimeout(resolve, delay));
    }
  }
  return request();
}

function downloadFile(url, options) {
  return transfer(async () => {
    const response = await fetch(url, options);
    // Preserve HTTP errors for the caller. Read inside the retry boundary
    // as a connection can break after the headers have arrived.
    if (!response.ok) return response;
    return new Response(await response.blob());
  });
}

function downloadArt(path) {
  return transfer(async () => {
    const image = new Image();
    image.src = path;
    await image.decode();
    return image;
  });
}

const $ = id => document.getElementById(id);
const filmNotes = {
  trailer: ['The Bells of Saltmere', 'A 30-second cut of the released game, with its own score and sound effects.'],
  gameplay: ['Hold the bridge', 'The full Bell Bridge scenario, from five Gold and a party of four to a new job for Bram.'],
  director: ['Two cameras, one clash', 'The trained view plays above the fixed view. Both show the same actions at the same time.'],
  farewell: ['Farewell, Odo', 'A separate run at Gull Abbey. Watch how Odo’s loss carries over to the party screen.'],
};

const cinema = $('cinema');
const player = $('player');
const pair = $('pair');
const starts = new WeakMap();

function stopClip(video) {
  starts.delete(video);
  video.pause();
}

async function startClip(video) {
  // Chrome can report a dropped first range request as a format error.
  // Retry startup only. Never rewind an active film or override a pause.
  const token = Symbol();
  starts.set(video, token);
  for (const delay of [350, 1200, 0]) {
    try {
      return await video.play();
    } catch (error) {
      if (!delay || !video.error || video.currentTime > 0 || error.name === 'NotAllowedError') throw error;
      await new Promise(resolve => setTimeout(resolve, delay));
      if (starts.get(video) !== token || document.hidden || !video.error ||
          (video === player && !cinema.open)) return;
      video.load();
    }
  }
}

function playFilm(link) {
  const key = link.dataset.film;
  const [title, note] = filmNotes[key];
  stopClip(pair);
  cinema.dataset.film = key;
  $('film-title').textContent = title;
  $('film-description').textContent = note;
  $('download').href = link.href;
  player.poster = 'images/' + key + '.webp';
  player.src = movieURL(link.href);
  player.setAttribute('aria-label', title);
  const track = document.createElement('track');
  track.kind = 'captions';
  track.label = 'English';
  track.srclang = 'en';
  const captions = 'captions/' + key + '.vtt';
  let retries = 0;
  track.onerror = () => {
    const delay = [350, 1200][retries++];
    if (delay) setTimeout(() => {
      if (track.isConnected && cinema.open) track.src = captions + '?retry=' + retries;
    }, delay);
  };
  track.src = captions;
  player.replaceChildren(track);
  cinema.showModal();
  startClip(player).catch(() => {}); // Native controls still allow playback.
}

for (const link of document.querySelectorAll('a[data-film]')) {
  link.addEventListener('click', event => {
    if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey || !cinema.showModal) return;
    event.preventDefault();
    playFilm(link);
  });
}
$('close').onclick = () => cinema.close();
cinema.addEventListener('click', event => {
  if (event.target !== cinema) return;
  const box = cinema.getBoundingClientRect();
  if (event.clientX < box.left || event.clientX > box.right || event.clientY < box.top || event.clientY > box.bottom) cinema.close();
});
cinema.addEventListener('close', () => {
  stopClip(player);
  player.removeAttribute('src');
  player.replaceChildren();
  player.load();
});

// Both takes are in one movie, stacked vertically. Selecting a take never
// changes the clock. The poster shows the same two frames before decoding.
const seek = $('seek');
const useWebM = document.documentElement.hasAttribute('data-webm') &&
  !player.canPlayType('video/mp4; codecs="avc1.640028"') &&
  player.canPlayType('video/webm; codecs="vp9"');
const movieURL = url => useWebM ? url.replace(/\.mp4$/, '.webm') : url;
if (useWebM) pair.src = movieURL(pair.src);
const icon = id => '<svg aria-hidden="true"><use href="#icon-' + id + '"/></svg>';
function take(patched) {
  pair.parentElement.classList.toggle('patched', patched);
  $('before').setAttribute('aria-pressed', String(!patched));
  $('after').setAttribute('aria-pressed', String(patched));
  $('take-label').textContent = patched ? 'After' : 'Before';
}
$('before').onclick = () => take(false);
$('after').onclick = () => take(true);
function motionLabel() {
  $('motion').innerHTML = icon(pair.paused ? 'play' : 'pause');
  $('motion').setAttribute('aria-label', (pair.paused ? 'Play' : 'Pause') + ' comparison clip');
}
$('motion').onclick = async () => {
  if (!pair.paused) return stopClip(pair);
  try { await startClip(pair); }
  catch { $('motion').title = 'Cannot play the clip. The still comparison is available.'; }
};
pair.addEventListener('play', motionLabel);
pair.addEventListener('pause', motionLabel);
pair.addEventListener('timeupdate', () => {
  if (!pair.paused) seek.value = Math.floor(pair.currentTime * 15);
});
function seekFrame() { pair.currentTime = (Number(seek.value) + 0.3) / 15; }
seek.addEventListener('input', () => {
  stopClip(pair);
  if (pair.readyState) seekFrame();
  else {
    pair.addEventListener('loadedmetadata', seekFrame, {once:true});
    if (pair.networkState !== pair.NETWORK_LOADING) pair.load();
  }
});
new IntersectionObserver(entries => {
  if (!entries[0].isIntersecting) stopClip(pair);
}).observe(pair);
document.addEventListener('visibilitychange', () => { if (document.hidden) stopClip(pair); });

// Apply to an allowlisted set of inputs. The patch, preimages and expected
// hashes all ship with the static site. No model or account is involved.
async function read(url) {
  const response = await downloadFile(url);
  if (!response.ok) throw Error('Missing replay data');
  return response.text();
}
async function sha256(text) {
  const hash = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return Array.from(new Uint8Array(hash), b => b.toString(16).padStart(2, '0')).join('');
}
function excerpt(patch) {
  const rows = patch.split('\n');
  const end = rows.findIndex(line => line.startsWith('+') && line.includes('burning_core('));
  if (end < 1) throw Error('Missing fireball hunk');
  const begin = rows.lastIndexOf('     case 1:', end);
  $('sample').replaceChildren(...rows.slice(begin, end + 1).map(raw => {
    const line = document.createElement('span');
    line.className = raw.startsWith('-') ? 'del' : raw.startsWith('+') ? 'add' : '';
    line.textContent = raw.slice(0, 1) + ' ' + raw.slice(1).replace(/^    /, '');
    return line;
  }));
}
function offerReplayReload() {
  // Browser module maps remember failed imports for the life of a page.
  // A user-initiated reload gives the example a clean module map.
  const button = $('apply');
  button.textContent = 'Reload example';
  button.disabled = false;
  $('status').textContent = 'The patch demo could not load.';
  button.onclick = () => {
    history.replaceState(null, '', '#patch');
    location.reload();
  };
}
async function initReplay() {
  const names = ['flourish.odin', 'volley_art.odin'];
  const button = $('apply');
  const status = $('status');
  const [patch, manifest, ...texts] = await Promise.all([
    read('replay/motion.patch'), read('replay/expected.json'),
    ...names.map(name => read('replay/before/' + name)),
  ]);
  const expected = JSON.parse(manifest);
  excerpt(patch);
  let matched = false;
  function reset() {
    matched = false;
    button.innerHTML = icon('play') + 'Apply patch';
    status.className = '';
    status.textContent = 'Local replay · no API calls';
    $('digests').replaceChildren();
    $('after').disabled = true;
    take(false);
  }
  button.onclick = async () => {
    if (matched) return reset();
    button.disabled = true;
    status.textContent = 'Applying and checking…';
    try {
      let patchling;
      try {
        patchling = await import('./vendor/patchling/applydiff.js');
      } catch {
        return offerReplayReload();
      }
      const files = Object.fromEntries(names.map((name, i) => [name, texts[i]]));
      const plan = patchling.planAnchored(patch, files);
      if (plan.pending.length || plan.hunks.length !== 14 || Object.keys(plan.files).length !== 2 ||
          !plan.hunks.every(h => h.status === 'matched')) throw Error('Unmatched hunk');
      for (const name of names) {
        const digest = await sha256(plan.files[name]);
        if (digest !== expected[name]) throw Error('Different output');
      }
      $('digests').replaceChildren(...names.map(name => {
        const item = document.createElement('li');
        item.textContent = name + ' · SHA-256 ' + expected[name];
        return item;
      }));
      status.className = 'ok';
      status.textContent = plan.hunks.length + '/14 hunks · both files match';
      button.innerHTML = icon('reset') + 'Reset';
      $('after').disabled = false;
      take(true);
      matched = true;
      if (!matchMedia('(prefers-reduced-motion: reduce)').matches && pair.paused) {
        startClip(pair).catch(() => {});
      }
    } catch {
      status.textContent = crypto.subtle ? 'Could not verify this patch. Reload to retry.' : 'Open over HTTPS or localhost to check hashes.';
    } finally { button.disabled = false; }
  };
  button.disabled = false;
}
initReplay().catch(() => {
  $('sample').textContent = 'The saved diff is available on GitHub.';
  offerReplayReload();
});
$('copy').onclick = async () => {
  let message = 'Copied';
  try { await navigator.clipboard.writeText($('commands').textContent); }
  catch {
    getSelection().selectAllChildren($('commands'));
    message = 'Text selected';
  }
  $('copy').textContent = message;
  setTimeout(() => { $('copy').innerHTML = icon('copy') + 'Copy'; }, 1800);
};

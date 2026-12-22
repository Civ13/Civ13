// Verifying a BYOND account on the page: a reminder while there is none, and the window that gives
// a code for the player's BYOND profile and checks it.
const $ = id => document.getElementById(id);
const AGAIN_MS = 60000, SOON_MS = 5000; // between two looks: once answered, or after a failure
const PLACES = { name: 'https://secure.byond.com/', code: 'https://secure.byond.com/members/-/account' };

export function startVerify({ post, browse }) {
  let done = false, step = 'name', busy = false;

  function show(next, said = '') {
    step = next;
    $('link-name').hidden = next !== 'name';
    $('link-code').hidden = next !== 'code';
    $('link-next').hidden = next === 'done';
    $('byond-site').hidden = next === 'done';
    $('link-next').textContent = next === 'code' ? 'Check' : 'Next';
    $('byond-site').textContent = next === 'code' ? 'Open my BYOND profile' : 'Open byond.com';
    $('link-said').textContent = said;
  }

  function verified() {
    done = true;
    $('unverified').hidden = $('risk').hidden = true;
  }

  /** Shows the reminder while the game knows no BYOND account for this player. */
  async function look() {
    const { status, body } = await post('/api/verify', {}).catch(() => ({}));
    const known = status === 200 && !body.error;
    if (known && body.linked) verified();
    else if (known && !done) $('unverified').hidden = false;
    if (!done) setTimeout(look, known ? AGAIN_MS : SOON_MS);
  }

  $('verify').onclick = () => { $('linking').hidden = false; if (step === 'name') $('byond').focus(); };
  $('link-close').onclick = () => { $('linking').hidden = true; };
  $('byond-site').onclick = () => browse(PLACES[step]);
  $('code').onfocus = () => $('code').select();
  $('copy').onclick = async () => {
    try { await navigator.clipboard.writeText($('code').value); } catch { $('code').select(); document.execCommand('copy'); }
    $('link-said').textContent = 'Copied.';
  };
  $('linking').onsubmit = async event => {
    event.preventDefault();
    const name = $('byond').value.trim();
    if (busy || !name) return;
    busy = $('link-next').disabled = true;
    $('link-said').textContent = step === 'code' ? 'Looking at your BYOND profile' : 'Asking for a code';
    const { body } = await post('/api/verify', { name, check: step === 'code' }).catch(() => ({ body: {} }));
    busy = $('link-next').disabled = false;
    const answer = body.answer ?? {};
    if (body.linked || answer.ok) {
      verified();
      return show('done', answer.message || `Your Discord account is linked to ${body.linked}.`);
    }
    if (answer.code) $('code').value = answer.code;
    show(answer.code ? 'code' : step, answer.message ?? body.message ?? "The game isn't answering right now.");
  };
  look();
}

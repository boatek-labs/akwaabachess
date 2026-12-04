(() => {
  const config = window.AKWAABA_CONFIG || {};
  const api = String(config.apiBaseUrl || '').replace(/\/$/, '');
  const clientId = config.googleClientId || '';
  const error = document.getElementById('auth-error');
  const setup = document.getElementById('setup-notice');
  const tokenKey = 'akwaaba_session';
  const session = () => localStorage.getItem(tokenKey);
  const showError = message => { error.textContent = message; };
  function showProfile(data) {
    document.getElementById('signed-out').style.display = 'none';
    const profile = document.getElementById('signed-in');
    profile.style.display = 'block';
    const user = data.user;
    document.getElementById('player-name').textContent = user.display_name;
    document.getElementById('player-email').textContent = user.email || '';
    const avatar = document.getElementById('avatar');
    avatar.src = user.avatar_url || 'assets/akwaaba-chess-mark.svg';
    const ratings = document.getElementById('ratings');
    ratings.replaceChildren();
    (data.ratings || []).forEach(item => {
      const card = document.createElement('div'); card.className = 'rating';
      const label = document.createElement('small'); label.textContent = item.time_control;
      const value = document.createElement('strong'); value.textContent = item.rating;
      card.append(label, value); ratings.appendChild(card);
    });
  }
  async function loadProfile() {
    if (!session() || !api) return;
    try {
      const response = await fetch(api + '/api/me', { headers: { Authorization: 'Bearer ' + session() } });
      if (!response.ok) { localStorage.removeItem(tokenKey); return; }
      showProfile(await response.json());
    } catch { showError('Could not reach the player service. Check your connection.'); }
  }
  async function credentialCallback(response) {
    showError('');
    try {
      const result = await fetch(api + '/api/auth/google', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ credential: response.credential })
      });
      const data = await result.json();
      if (!result.ok) throw new Error(data.error || 'Sign-in failed.');
      localStorage.setItem(tokenKey, data.token);
      showProfile({ user: data.user, ratings: [] });
      loadProfile();
    } catch (err) { showError(err.message || 'Sign-in could not be completed.'); }
  }
  function initGoogle() {
    if (!api || !clientId) {
      setup.hidden = false;
      setup.textContent = 'Sign-in is not enabled yet. Configure the Google client ID and API address in web/config.js, then deploy the API with the matching OAuth client ID.';
      return;
    }
    const wait = setInterval(() => {
      if (!window.google?.accounts?.id) return;
      clearInterval(wait);
      window.google.accounts.id.initialize({ client_id: clientId, callback: credentialCallback, auto_select: false });
      window.google.accounts.id.renderButton(document.getElementById('google-button'), { theme: 'outline', size: 'large', shape: 'rectangular', text: 'continue_with', width: 340 });
    }, 100);
    setTimeout(() => clearInterval(wait), 12000);
  }
  document.getElementById('sign-out').addEventListener('click', () => {
    localStorage.removeItem(tokenKey);
    document.getElementById('signed-in').style.display = 'none';
    document.getElementById('signed-out').style.display = 'block';
    if (window.google?.accounts?.id) window.google.accounts.id.disableAutoSelect();
  });
  initGoogle();
  loadProfile();
})();
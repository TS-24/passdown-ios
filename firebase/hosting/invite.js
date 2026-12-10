// The code comes from the address bar, so keep only what an invite code can contain
// (Invite.codeAlphabet in the app) and show it as text, never as markup.
const code = (location.pathname.split('/').pop() || '')
  .toUpperCase()
  .replace(/[^ABCDEFGHJKMNPQRSTUVWXYZ2-9]/g, '');
const codeLabel = document.getElementById('code');
const open = document.getElementById('open');

if (code.length === 10) {
  codeLabel.textContent = code;
  open.href = 'passdown://invite/' + code;
} else {
  codeLabel.textContent = "This link is missing its invite code. Ask the student who sent it for a new one.";
  codeLabel.classList.remove('code');
  open.hidden = true;
}

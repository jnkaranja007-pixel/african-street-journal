// The paper's own social accounts. Once a handle is set here, every page shows a
// "Follow" link to it and the app's follow prompt offers it. Handles only, never a
// token: the posting tokens are GitHub secrets (see scripts/post-social.ps1).
//   telegram:  the public channel name without the @, e.g. 'africanstreetjournal'
//   bluesky:   the full handle, e.g. 'africanstreetjournal.bsky.social'
//   x, instagram, youtube: the handle without the @
//   whatsapp:  the WhatsApp Channel's id, the part after whatsapp.com/channel/
//   kitForm:   the number of the sign-up form at kit.com. It switches on the sign-up page,
//              /email/, and the links to it (scripts/morning-mail.ps1)
// The About-menu Follow row lives in info-panel.js; keep its handles in step with these.
window.ASJ_SOCIAL = { whatsapp: '0029Vb9FDpiCRs1xMjnqBy3Q', telegram: 'theafricanstreetjournal', bluesky: '', x: 'thestreetafrica', instagram: 'theafricanstreetjournal', youtube: 'theafricanstreetjournal', kitForm: '' };

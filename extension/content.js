// Reports ad start/stop to background.js. A 1 s check of a few properties costs next to nothing,
// and only state changes are sent.
let last = false;
setInterval(() => {
  const meta = navigator.mediaSession && navigator.mediaSession.metadata;
  const ad = detectAd({
    adShowing: !!document.querySelector(".ad-showing"),
    title: document.title,
    mediaTitle: meta && meta.title,
    mediaArtist: meta && meta.artist,
  });
  if (ad !== last) {
    last = ad;
    chrome.runtime.sendMessage({ ad }).catch(() => {});  // extension reloaded: ignore
  }
}, 1000);

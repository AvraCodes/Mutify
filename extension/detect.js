// Pure ad check, shared by content.js and test.js.
// Signals: YouTube/YouTube Music put .ad-showing on the player; most web players label ads
// "Advertisement" (or "Ad"/"Sponsored") in the tab title or in the Media Session metadata.
const AD_LABEL = /^(advertisement|ad|sponsored)$|^advertisement\b|\badvertisement$/i;

function detectAd({ adShowing, title, mediaTitle, mediaArtist }) {
  return !!adShowing || [title, mediaTitle, mediaArtist].some(t => !!t && AD_LABEL.test(t.trim()));
}

if (typeof module !== "undefined") module.exports = { detectAd };

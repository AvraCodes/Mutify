// node extension/test.js
const assert = require("assert");
const { detectAd } = require("./detect.js");
assert(detectAd({ adShowing: true, title: "Lofi beats - YouTube Music" }));
assert(detectAd({ title: "Advertisement · Spotify" }));
assert(detectAd({ mediaTitle: "Advertisement", mediaArtist: "Spotify" }));
assert(detectAd({ mediaTitle: "Ad" }));
assert(detectAd({ mediaArtist: " Sponsored " }));
assert(!detectAd({ title: "Bad Guy • Billie Eilish", mediaTitle: "Bad Guy", mediaArtist: "Billie Eilish" }));
assert(!detectAd({ title: "Adele - Hello", mediaTitle: "Hello", mediaArtist: "Adele" }));
assert(!detectAd({ mediaTitle: "Ad Astra" }));
assert(!detectAd({}));
console.log("detect ok");

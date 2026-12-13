// Mutes a tab while its page reports an ad. Only unmutes tabs Mutify muted itself,
// so a tab you muted by hand stays muted. State lives in storage.session because
// the service worker can be stopped between ads.
chrome.runtime.onMessage.addListener(async ({ ad }, sender) => {
  const tab = sender.tab;
  if (!tab || tab.id == null) return;
  const key = "muted:" + tab.id;
  const mutedByUs = (await chrome.storage.session.get(key))[key];

  if (ad && !tab.mutedInfo?.muted) {
    await chrome.tabs.update(tab.id, { muted: true });
    await chrome.storage.session.set({ [key]: true });
    chrome.action.setBadgeText({ tabId: tab.id, text: "AD" });
    const { count = 0 } = await chrome.storage.local.get("count");
    await chrome.storage.local.set({ count: count + 1 });
    chrome.action.setTitle({ title: `Mutify: ads muted ${count + 1}` });
  } else if (!ad && mutedByUs) {
    await chrome.tabs.update(tab.id, { muted: false });
    await chrome.storage.session.remove(key);
    chrome.action.setBadgeText({ tabId: tab.id, text: "" });
  }
});

chrome.tabs.onRemoved.addListener(id => chrome.storage.session.remove("muted:" + id));

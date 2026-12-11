function apply(on) {
  if (on) chrome.power.requestKeepAwake('display');
  else chrome.power.releaseKeepAwake();
  chrome.action.setBadgeText({ text: on ? 'ON' : '' });
}

const restore = async () => apply((await chrome.storage.session.get('on')).on === true);

chrome.action.onClicked.addListener(async () => {
  const on = !(await chrome.storage.session.get('on')).on;
  await chrome.storage.session.set({ on });
  apply(on);
});

restore();

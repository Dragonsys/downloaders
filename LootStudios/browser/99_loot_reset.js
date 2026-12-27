// Loot Studios - forget everything the collector has saved in this browser.
// Only needed if you want to start completely fresh.
// Hide unrelated Console "noise" (red errors/warnings from the site's own scripts): click the
// gear icon at the top right of the Console, tick "Hide network" and "Selected context only".
localStorage.removeItem('lootAllBundles');
localStorage.removeItem('lootBundlePages');
localStorage.removeItem('lootBundleNames');
localStorage.removeItem('lootNoAllChecked');
localStorage.removeItem('lootDonePages');
localStorage.removeItem('lootImages');
console.log('Collector data cleared.');

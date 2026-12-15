// Heroes Infinite - forget everything the collector has saved in this browser.
// Hide unrelated Console "noise" (red errors/warnings from the site's own scripts): click the
// gear icon at the top right of the Console, tick "Hide network" and "Selected context only".
localStorage.removeItem('hiDownloads');
localStorage.removeItem('hiProducts');
localStorage.removeItem('hiPosts');
localStorage.removeItem('hiImages');
localStorage.removeItem('hiCovers');
console.log('Collector data cleared.');

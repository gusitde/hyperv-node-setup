  // The light / dark button: it sets data-theme on the page, and the choice is kept for the session only.
  var root = document.documentElement;
  var button = document.getElementById('theme');
  function dark() {
    return root.getAttribute('data-theme') === 'dark' ||
      (!root.getAttribute('data-theme') && window.matchMedia('(prefers-color-scheme: dark)').matches);
  }
  button.addEventListener('click', function () { root.setAttribute('data-theme', dark() ? 'light' : 'dark'); });

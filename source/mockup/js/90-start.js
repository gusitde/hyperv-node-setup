  function addStateButtons() {
    STATES.forEach(function (s, i) {
      var b = document.createElement('button');
      b.type = 'button'; b.textContent = s.name;
      b.addEventListener('click', function () { renderMenu(i); });
      $('states').appendChild(b);
    });
  }
  function listen() {
    $('answer').addEventListener('keydown', function (e) {
      if (e.key === 'Enter') { e.preventDefault(); submit(); }
    });
    $('next').addEventListener('click', function () { show(cur + 1, true); });
    $('prev').addEventListener('click', function () { show(cur - 1, true); });
    document.addEventListener('keydown', onKey);
    $('theme').addEventListener('click', toggleTheme);
  }
  buildGroups();
  listen();
  addStateButtons();
  renderMenu(2);
  show(0, false);

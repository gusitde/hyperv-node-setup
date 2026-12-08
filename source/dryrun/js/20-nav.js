  // The index is open on a wide screen and closed on a narrow one; a link in it closes it again on a narrow screen.
  var details = document.getElementById('index-box');
  var wide = window.matchMedia('(min-width: 1100px)');
  function place() { details.open = wide.matches; }
  place();
  wide.addEventListener('change', place);
  details.addEventListener('click', function (event) {
    if (event.target.closest('a') && !wide.matches) { details.open = false; }
  });

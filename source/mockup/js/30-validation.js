  function ip4(t) {
    var m = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})\/(\d{1,2})$/.exec(t);
    if (!m) return '';
    var o = [+m[1], +m[2], +m[3], +m[4]], p = +m[5];
    if (o.some(function (x) { return x > 255; }) || p < 1 || p > 32) return '';
    var ip = ((o[0] * 16777216) + (o[1] * 65536) + (o[2] * 256) + o[3]), blk = Math.pow(2, 32 - p), net = ip - (ip % blk);
    return [Math.floor(net / 16777216) % 256, Math.floor(net / 65536) % 256, Math.floor(net / 256) % 256, net % 256].join('.') + '/' + p;
  }
  function good(value) { return { ok: true, value: value }; }
  function refused(why) { return { ok: false, why: why }; }
  // The script's checks (Test-SettingValue), in short. Returns { ok, value, why }.
  function check(q, raw) {
    var t = String(raw).trim();
    if (t === '') return checkEmpty(q);
    var one = CHECKS[q.type];
    return one ? one(q, t) : good(t);
  }
  function checkEmpty(q) {
    // Enter keeps the value shown in [brackets], as the script does (question 13 shows the ports' VLAN).
    var sh = shown(q);
    if (sh !== '' || !q.required) return { ok: true, value: sh !== '' ? A[q.key] : q.def, keep: true };
    return { ok: false, cancel: true, why: 'Enter on a question without a default cancels the run. Nothing is changed.' };
  }
  function checkCluster(q, t) {
    var name = 'a computer name like AZL-CL01 or azl-cl01.corp.example (letters, digits, hyphens and dots)';
    if (/^[\d.]+$/.test(t)) return refused(q.key + ': ' + name + ', not an address: Windows signs in to the cluster by name only');
    if (!/^[A-Za-z0-9]([A-Za-z0-9-]{0,62})(\.[A-Za-z0-9-]{1,63})*$/.test(t)) return refused(q.key + ': ' + name);
    if (/^nocluster/i.test(t)) {
      return refused("'" + t + "' was not found in DNS or Active Directory. Give the cluster's network name (the one Failover Cluster " +
        "Manager and Get-Cluster show, not its name in Azure), or the name of one of its nodes.");
    }
    return good(t);
  }
  function checkInt(q, t) {
    if (!/^\d+$/.test(t)) return refused(q.key + ': a whole number is needed');
    var v = +t;
    return (v < q.min || v > q.max) ? refused(q.key + ': between ' + q.min + ' and ' + q.max) : good(String(v));
  }
  function checkChoice(q, t) {
    var hit = q.choices.filter(function (c) { return c.toLowerCase() === t.toLowerCase(); })[0];
    return hit ? good(hit) : refused(q.key + ': one of ' + q.choices.join(', '));
  }
  function checkBool(q, t) {
    if (/^(y|yes|j|ja|true|1)$/i.test(t)) return good('y');
    if (/^(n|no|nein|false|0)$/i.test(t)) return good('n');
    return refused(q.key + ': y or n');
  }
  var CHECKS = {
    letter: function (q, t) {
      t = t.replace(/[:\\]+$/, '');
      return /^[D-Zd-z]$/.test(t) ? good(t.toUpperCase()) : refused(q.key + ': one letter from D to Z');
    },
    label: function (q, t) {
      return /^[A-Za-z0-9 _-]{1,32}$/.test(t) ? good(t) : refused(q.key + ': letters, digits, space, _ or -, at most 32');
    },
    cidr: function (q, t) {
      var n = ip4(t);
      return n ? good(n) : refused(q.key + ": '" + t + "' is not an IPv4 subnet like 10.10.50.0/24");
    },
    int: checkInt,
    switchname: function (q, t) {
      return (t.length <= 100 && !/[\\\/:*?"<>|\[\]]/.test(t)) ? good(t)
        : refused(q.key + ': a name of 1 to 100 characters, without \\ / : * ? " < > | [ ]');
    },
    vmname: function (q, t) {
      return /^[A-Za-z0-9][A-Za-z0-9._-]{0,62}$/.test(t) ? good(t)
        : refused(q.key + ': letters, digits, . _ -, starting with a letter or digit, at most 63');
    },
    choice: checkChoice,
    version: function (q, t) {
      t = t.replace(',', '.');
      return q.choices.indexOf(t) >= 0 ? good(t) : refused(q.key + ': one of ' + q.choices.join(', '));
    },
    iso: function (q, t) {
      t = t.replace(/^["']|["']$/g, '');
      return /\.iso$/i.test(t) ? good(t) : refused(q.key + ": '" + t + "': the file name does not end in .iso");
    },
    cluster: checkCluster,
    bool: checkBool
  };

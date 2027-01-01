  // ---------- second half of the screens: trusted upload, site care, running on this PC ----------
  // lib\dash_server.ps1 puts this file inside the script of dashboard.html
  Object.assign(MESSAGES, {
    trust: '믿는 폴더인지 먼저 확인해 주세요.',
    parts: '필요한 부품을 먼저 설치해야 해요. 폴더를 다시 골라 주세요.',
    envkey: '이름은 영어, 숫자, _ 만 쓸 수 있고 숫자로 시작할 수 없어요.',
    envvalue: '값을 입력해 주세요. (5000자까지)',
    target: '사이트를 다시 골라 주세요.',
    name: '주소 이름은 영어 소문자, 숫자, - 만 쓸 수 있어요.',
    team: '팀을 다시 골라 주세요.',
    start: '시작하지 못했어요. Node.js 와 Netlify 도구를 확인해 주세요.'
  });

  // Netlify adds a number to a name that is taken, and says so only in the address
  function renamed(wanted, got) {
    if (!wanted || !got || wanted === got) return null;
    return h('div', { class: 'note warn' }, '"' + wanted + '" 는 이미 쓰는 이름이라 "' + got + '" 로 만들었어요.');
  }

  // a second click before anything that changes or removes something
  function ask(title, text, yes, fn, back) {
    show('ask', [
      h('h1', null, title),
      h('div', { class: 'note warn' }, text),
      button('yes', yes, function () { run(fn); }, 'live big'),
      button('no', '아니요', function () { run(back); }, 'big')
    ]);
  }

  // ---------- upload of a project netlify has to run in ----------
  function confirmFull(found) {
    show('fullcheck', [
      h('h1', null, '이 프로젝트를 믿나요?'),
      h('p', { class: 'small path' }, found.dir),
      h('div', { class: 'note warn' }, '서버 기능이나 특별한 설정이 있는 프로젝트예요. 올리려면 Netlify 가 이 폴더 안에서 실행되고, 폴더에 적힌 명령과 플러그인도 내 컴퓨터에서 실행됩니다. 내가 만들었거나 믿을 수 있는 폴더일 때만 누르세요.'),
      found.buildCommand ? h('div', { class: 'card' }, h('p', { class: 'path' }, '빌드 명령: ', h('code', null, found.buildCommand))) : null,
      found.needsParts ? h('p', null, '먼저 부품을 설치합니다: ', h('code', null, 'npm install')) : null,
      found.filtered ? h('p', { class: 'small' }, '함수 코드와 package.json 같은 설정 파일은 빼고 올립니다. 그 밖의 파일은 주소를 알면 누구나 볼 수 있어요.') : null,
      button('trust', '믿는 폴더예요, 계속', function () { run(function () { return trusted(found); }, again(found.dir)); }, 'pri big'),
      button('other', '다른 폴더 고르기', function () { run(chooseFolder); }, 'big')
    ]);
  }

  async function trusted(found) {
    if (found.needsParts) {
      var log = working('필요한 부품을 설치하는 중입니다', '몇 분 걸릴 수 있어요.');
      await job({ act: 'parts', dir: found.dir, confirm: 'YES' }, log);
      found.needsParts = false;
    }
    return checkFiles(found, found.scan);
  }

  // ---------- my sites ----------
  async function sites() {
    working('내 사이트 목록을 불러오는 중입니다');
    var list = await job({ act: 'sites' });
    show('sites', [
      h('h1', null, '내 사이트 ' + list.length + '개'),
      list.map(function (s) {
        return h('div', { class: 'card' }, h('b', null, s.name), h('p', { class: 'small path' }, s.url),
          h('div', { class: 'row' },
            button('site-open', '열어 보기', function () { openUrl(s.url); }),
            button('manage', '관리', function () { manage(s); }, 'pri')));
      }),
      list.length ? null : h('p', null, '아직 사이트가 없어요. 처음 화면에서 올려 보세요.'),
      button('new-site', '빈 사이트 만들기', function () { run(newSite); }, 'big')
    ]);
  }

  async function newSite() {
    working('팀을 확인하는 중입니다');
    var teams = await job({ act: 'teams' });
    if (!teams.length) throw { code: 'noteam' };
    var name = h('input', { type: 'text', 'data-id': 'site-name', value: suggestName('my-site'), maxlength: '63', 'aria-label': '새 사이트 주소 이름', spellcheck: 'false' });
    var team = h('select', { 'aria-label': '팀' }, teams.map(function (t) { return h('option', { value: t.slug }, t.name || t.slug); }));
    show('newsite', [
      h('h1', null, '빈 사이트 만들기'),
      h('div', { class: 'card' }, name, teams.length > 1 ? team : null),
      button('create', '만들기', function () {
        var body = { act: 'site-create', newName: name.value, team: team.value };
        run(async function () {
          working('사이트를 만드는 중입니다');
          var made = await job(body);
          var note = renamed(body.newName, made.name);
          if (!note) return sites();
          show('created', [h('h1', null, '사이트를 만들었어요'), note, button('back', '목록으로', function () { run(sites); }, 'pri big')]);
        }, function () { run(newSite); });
      }, 'pri big'),
      button('back', '목록으로', function () { run(sites); }, 'big')
    ]);
  }

  function manage(s) {
    flow++;
    show('manage', [
      h('h1', null, s.name),
      h('p', { class: 'small path' }, s.url),
      h('div', { class: 'row' },
        button('site-open', '사이트 열기', function () { openUrl(s.url); }),
        s.admin ? button('site-admin', '관리 페이지 열기', function () { openUrl(s.admin); }) : null),
      h('div', { class: 'tiles' },
        button('env', '환경변수', function () { run(function () { return envScreen(s); }); }),
        button('deploys', '배포 기록', function () { run(function () { return deploysScreen(s); }); }),
        button('functions', '함수 목록', function () { run(function () { return functionsScreen(s); }); }),
        button('logs', '로그 보기', function () { run(function () { return logsScreen(s, '24h'); }); })),
      button('back', '목록으로', function () { run(sites); }, 'big')
    ]);
  }

  function backTo(s) { return button('back', '"' + s.name + '" 관리로', function () { manage(s); }, 'big'); }

  async function envScreen(s) {
    working('환경변수를 불러오는 중입니다');
    var found = await job({ act: 'site-env', siteId: s.id });
    var names = found.names;
    var warn = h('p', { class: 'small', role: 'alert' });
    var key = h('input', { type: 'text', 'data-id': 'env-name', placeholder: '이름 (예: API_KEY)', 'aria-label': '환경변수 이름', spellcheck: 'false' });
    var value = h('input', { type: 'password', 'data-id': 'env-value', placeholder: '값', 'aria-label': '환경변수 값', autocomplete: 'off' });
    var back = function () { return envScreen(s); };
    // a one-line box drops line breaks without a word, which spoils keys and certificates
    value.addEventListener('paste', function (e) {
      if (!/[\r\n]/.test(e.clipboardData.getData('text').replace(/[\r\n]+$/, ''))) return;
      e.preventDefault();
      warn.textContent = '여러 줄짜리 값은 여기에 넣으면 줄바꿈이 사라져요. Netlify 사이트의 환경변수 화면에서 넣어 주세요.';
    });
    function change(body) {
      return async function () { working('저장하는 중입니다'); await job(body); await envScreen(s); };
    }
    function save() {
      var body = { act: 'site-env-set', siteId: s.id, key: key.value.trim(), value: value.value, confirm: 'YES' };
      if (names.indexOf(body.key) < 0) return run(change(body), function () { run(back); });
      ask('"' + body.key + '" 값을 덮어쓸까요?', '지금 값은 사라지고, 진짜 공개 · 미리보기 · 내 컴퓨터의 값이 모두 새 값으로 바뀝니다.', '덮어쓰기', change(body), back);
    }
    function remove(name) {
      ask('"' + name + '" 를 지울까요?', '이 값을 쓰는 사이트 기능이 다음 배포부터 동작하지 않을 수 있어요.', '지우기',
        change({ act: 'site-env-unset', siteId: s.id, key: name, confirm: 'YES' }), back);
    }
    show('env', [
      h('h1', null, '환경변수 ' + names.length + '개'),
      h('p', { class: 'small' }, '값은 화면에 보이지 않아요. 바꾸려면 같은 이름으로 다시 저장하세요. 바뀐 값은 다음 배포부터 적용돼요.'),
      names.map(function (n) {
        return h('div', { class: 'card' }, h('b', null, n), h('div', { class: 'row' }, button('env-remove', '지우기', function () { remove(n); })));
      }),
      found.shared.length ? h('p', { class: 'small' }, '팀 전체에 설정된 값 (여기서는 못 바꾸고, Netlify 사이트에서 관리해요): ' + found.shared.join(', ')) : null,
      h('div', { class: 'card' }, key, value, warn, button('env-save', '저장', save, 'pri')),
      backTo(s)
    ]);
  }

  var STATES = { ready: '완료', building: '만드는 중', error: '실패', enqueued: '대기 중', processing: '처리 중', uploading: '올리는 중' };

  async function deploysScreen(s) {
    working('배포 기록을 불러오는 중입니다');
    var items = (await job({ act: 'site-deploys', siteId: s.id })).items;
    show('deploys', [
      h('h1', null, '최근 배포 ' + items.length + '건'),
      items.map(function (d) {
        return h('div', { class: 'card' },
          h('b', null, (STATES[d.state] || d.state) + ' · ' + (d.context === 'production' ? '진짜 공개' : '미리보기')),
          h('p', { class: 'small' }, new Date(d.created).toLocaleString('ko-KR') + (d.title ? ' · ' + d.title : '')),
          d.error ? h('p', { class: 'small path' }, d.error) : null,
          d.url ? h('div', { class: 'row' }, button('deploy-open', '열어 보기', function () { openUrl(d.url); })) : null);
      }),
      items.length ? null : h('p', null, '아직 배포한 적이 없어요.'),
      backTo(s)
    ]);
  }

  async function functionsScreen(s) {
    working('함수 목록을 불러오는 중입니다');
    var names = (await job({ act: 'site-functions', siteId: s.id })).names;
    show('functions', [
      h('h1', null, '함수 ' + names.length + '개'),
      names.length ? h('div', { class: 'card' }, h('ul', null, names.map(function (n) { return h('li', null, n); }))) : h('p', null, '이 사이트에는 배포된 함수가 없어요.'),
      backTo(s)
    ]);
  }

  async function logsScreen(s, since) {
    working('로그를 불러오는 중입니다');
    var text = (await job({ act: 'site-logs', siteId: s.id, since: since })).text;
    function range(value, label) {
      return button('since-' + value, label, function () { run(function () { return logsScreen(s, value); }); }, value === since ? 'pri' : '');
    }
    show('logs', [
      h('h1', null, '로그'),
      h('div', { class: 'row' }, range('1h', '1시간'), range('24h', '하루'), range('7d', '7일')),
      h('pre', { style: 'max-height:420px' }, text || '이 기간에는 로그가 없어요.'),
      backTo(s)
    ]);
  }

  // ---------- running on this PC ----------
  var KINDS = { dev: '미리보기 서버', build: '빌드', functions: '함수 서버' };

  async function localStart() {
    var now = await api('/api/local');
    if (now.running) return localView();
    working('폴더를 골라 주세요', '지금 뜬 "폴더 찾아보기" 창에서 프로젝트 폴더를 고르세요. 창이 안 보이면 작업 표시줄을 확인해 주세요.');
    var picked = await api('/api/pick', {});
    if (!picked.dir) return home();
    var f = await api('/api/local-inspect', { dir: picked.dir });
    if (f.ok) return localChoose(f);
    show('blocked', [
      h('h1', null, '이 폴더는 실행할 수 없어요'),
      h('p', { class: 'small path' }, picked.dir),
      h('div', { class: 'note bad' }, f.message),
      button('other', '다른 폴더 고르기', function () { run(localStart); }, 'big')
    ]);
  }

  function localChoose(f) {
    var labels = { dev: '미리보기 서버 켜기', build: '빌드하기 (완성본 만들기)', functions: '함수 서버 켜기' };
    show('local', [
      h('h1', null, '무엇을 실행할까요?'),
      h('p', { class: 'small path' }, f.dir),
      h('div', { class: 'note warn' }, '이 폴더의 프로그램이 내 컴퓨터에서 실행됩니다. 내가 만들었거나 믿을 수 있는 폴더일 때만 누르세요.'),
      h('p', { class: 'small' }, '서버를 켜면 같은 와이파이의 다른 기기에서도 접속될 수 있어요. 카페·회사 와이파이에서는 켜지 마세요.'),
      f.needsParts ? h('p', null, '처음에는 부품을 설치합니다: ', h('code', null, 'npm install')) : null,
      f.kinds.map(function (kind) {
        return button('local-' + kind, labels[kind], function () { run(function () { return startKind(f, kind); }, function () { run(function () { localChoose(f); }); }); }, 'pri big');
      }),
      button('other', '다른 폴더 고르기', function () { run(localStart); }, 'big')
    ]);
  }

  async function startKind(f, kind) {
    if (f.needsParts) {
      var log = working('필요한 부품을 설치하는 중입니다', '몇 분 걸릴 수 있어요.');
      await job({ act: 'local-parts', dir: f.dir, confirm: 'YES' }, log);
      f.needsParts = false;
    }
    working(KINDS[kind] + ' 시작하는 중입니다');
    var r = await api('/api/local-start', { kind: kind, dir: f.dir, confirm: 'YES' });
    if (r.err) throw { code: r.err, message: r.message };
    return localView();
  }

  function localTitle(s) {
    var name = KINDS[s.kind] || '실행';
    if (s.running) return name + ' 실행 중';
    if (s.stopped) return name + ' 중지했어요';
    return s.code === 0 ? name + ' 끝났어요' : name + ' 가 실패했어요';
  }

  async function localView() {
    var mine = flow, url = '';
    var title = h('h1', null, ''), where = h('p', { class: 'small path' });
    var open = button('local-open', '열어 보기', function () { openUrl(url); }, 'pri big');
    var log = h('pre', { style: 'max-height:380px' });
    var hint = h('div', { class: 'note warn' }, '어떤 명령으로 실행할지 정하지 못했어요. 프로젝트의 netlify.toml 에 [dev] command 또는 [build] command 를 적어 주세요.');
    var noPage = h('p', { class: 'small' }, '함수 서버에는 첫 화면이 없어요. 열었을 때 "Function not found" 가 보이면, 주소 뒤에 /.netlify/functions/함수이름 (또는 함수에 정한 경로)을 붙여 주세요.');
    var stop = button('local-stop', '중지', function () { api('/api/local-stop', {}).catch(failed); }, 'live big');
    var more = button('local-again', '다른 작업 실행', function () { run(localStart); }, 'big');
    show('running', [title, where, hint, noPage, open, log, stop, more]);
    while (mine === flow) {
      var s = await api('/api/local');
      if (mine !== flow) return;
      url = s.url;
      title.textContent = localTitle(s);
      where.textContent = s.dir;
      // only addresses on this PC are opened, and the server accepts https only for the rest
      open.hidden = !url;
      stop.hidden = !s.running;
      more.hidden = s.running;
      noPage.hidden = !(url && s.kind === 'functions');
      hint.hidden = !/Detected commands for/.test(s.log);
      var text = s.log.slice(-8000);
      if (log.textContent !== text) { log.textContent = text; log.scrollTop = log.scrollHeight; }
      if (!s.running) return;
      await sleep(800);
    }
  }

  // ---------- another account ----------
  function switchAccount() {
    ask('다른 계정으로 로그인할까요?', '지금 계정에서 로그아웃한 뒤 로그인 페이지를 엽니다. 브라우저에 지금 계정이 로그인돼 있으면 그 화면에서 먼저 로그아웃하세요.', '로그아웃하고 로그인',
      async function () {
        working('로그아웃하는 중입니다');
        await job({ act: 'logout' });
        sessionName = null;
        info = await api('/api/info');
        await login(home);
      }, home);
  }

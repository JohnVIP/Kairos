import {
  DESIGN,
  PageGeometry,
  PageMotion,
  WebGLPaperFlip,
  drawRoundedRectPath,
  drawPunchedHoles,
  drawWireHalf,
} from './flip-engine.js?v=20261228b';

(() => {
  'use strict';

  /* ========================================================================
     1. I18N (ZH / EN)
     ======================================================================== */
  const I18N = {
    zh: {
      'brand.name': '知时',
      'nav.features': '特性',
      'nav.theatre': '小剧场',
      'nav.prints': '岁时印谱',
      'nav.labs': '天气与状态栏',
      'nav.faq': '常见问题',
      'nav.download': '下载',
      'nav.get': '免费获取',
      'hero.badge': 'v0.6.8 · Apple 已公证 · 原生 Metal · MIT 开源',
      'hero.title1': '把一本会翻页的纸质台历，',
      'hero.title2': '安静放回 Mac 桌面。',
      'hero.desc': '知时（Kairos）以真实 105×148 mm A6 台历比例、离线烘焙纸纹与 Metal 3D 物理翻页打造。没有冗余侧边栏与打扰弹窗，将公历、农历节气、氛围天气、每日待办、纸面小剧场与岁时印谱，轻轻收进一页纸里。',
      'hero.ctaDownload': '免费下载 macOS 版',
      'hero.ctaGithub': 'GitHub 开源仓库',
      'hero.m1': '第三方运行时依赖',
      'hero.m2': 'Metal 物理翻页',
      'hero.m3': '本地沙盒零追踪',
      'cal.today': '今天',
      'cal.hint': '↑ 向上拖拽纸页体验 3D 翻页 · 勾选待办 · 点击月份或天气展开浮层',
      'paper.ivory': '暖白',
      'paper.graphite': '石墨',
      'paper.forest': '墨绿',
      'feat.kicker': '核心价值',
      'feat.title': '少即是多，每一处细节皆为长久陪伴。',
      'feat.sub': '没有繁杂日程表的压迫感，却在抬眼之间给出日期、节气、天色与今日要事。',
      'feat.c1.t': '每日待办 + 离线节气日签兜底',
      'feat.c1.d': '纸面直接点击复选框打勾，支持一键顺延近 7 天未完成事项；当天没有待办时，自动呈现离线内置的二十四节气三候与 64 条四季短笺，过去与未来每一页都自然饱满。',
      'feat.c2.t': '真实 A6 比例与 Metal 翻页',
      'feat.c2.d': '105×148 mm 实体比例，支持直尺毫米级屏幕校准；实时纸张弯曲网格、纸背渲染与阻尼归位，支持连续 10 次独立滑动排队。',
      'feat.c3.t': '干支农历 & 二十四节气',
      'feat.c3.d': '基于天文黄经精确推算全年二十四节气，内置闰月、干支生肖、传统节日朱砂标与低调节庆纸面，全年份离线精准。',
      'feat.c4.t': '贴合壁纸 · 防误触手势',
      'feat.c4.d': '默认固定在壁纸之上、普通窗口之下，也可随时切换普通窗口模式；智能过滤触控板惯性与滚轮误触，拖动钢圈自由挪位。',
      'feat.c5.t': 'App Sandbox 零追踪，原生极致轻量',
      'feat.c5.d': '纯原生 Swift 5 + AppKit + Metal 打造，安装包不足 6 MB，无登录账号、无埋点统计，完整声明 PrivacyInfo.xcprivacy，MIT 协议开源可审计。',
      'theatre.kicker': '翻页小剧场 · Paper Theatre',
      'theatre.title': '十二个月，十二则藏在纸页里的七幕微故事。',
      'theatre.sub': '每一天翻过一页，雪狐便多走一步，纸船便更近灯塔一寸。拖动下方滑块或点击回放，预览这一周七天的诗意流转。',
      'theatre.s12': '十二月 · 雪狐',
      'theatre.s3': '三月 · 纸船',
      'theatre.s10': '十月 · 望月',
      'theatre.play': '回放一周',
      'theatre.pause': '暂停回放',
      'prints.kicker': '岁时印谱 · Seasonal Prints',
      'prints.title': '一季六印，集齐二十四节气的东方版画。',
      'prints.sub': '每逢节气，亲手为当季画卷落下一枚朱砂印，逐层叠印出山峦、流云、草木与飞鸟。集满六印即可一键保存 4K 高清桌面壁纸。',
      'prints.winter': '冬 · 玄冥',
      'prints.spring': '春 · 东君',
      'prints.summer': '夏 · 熏风',
      'prints.autumn': '秋 · 素商',
      'prints.stamp': '落一枚节气印',
      'prints.complete': '本季六印已集齐 ✓',
      'prints.reset': '重置试印',
      'prints.unlocked': '六印已成 · 可导出 3840×2160 4K 壁纸',
      'labs.kicker': '实时交互实验室',
      'labs.title': '天色入纸，状态栏亦随心而变。',
      'labs.sub': '直接点击切换不同天色与 8 种 macOS 原生状态栏形态，感受真实桌面体验。',
      'labs.wxTitle': '晴雨签 · 氛围天气详情',
      'labs.wxSub': 'Open-Meteo 免 Key · 前 31 天至后 15 天 · 5 日预报条',
      'labs.mbTitle': '8 种原生菜单栏显示形态',
      'labs.mbSub': '18×18 pt 矢量模板图标，浅深色壁纸自动反色',
      'labs.mbToggle': '切换深色菜单栏',
      'labs.mbToggleLight': '切换浅色菜单栏',
      'wx.clear': '晴',
      'wx.rain': '雨',
      'wx.snow': '雪',
      'wx.cloud': '阴',
      'wx.live': '实况',
      'mail.kicker': '知时邮局 · Local Letters',
      'mail.title': '给未来的自己写一封仅存本机的信。',
      'mail.desc': '最多 500 字，封存于本机沙盒，不上传任何服务器。收信日到来时，纸页顶部悄然浮现一枚「有信」印记。',
      'mail.sampleDate': '寄自 2026年12月 · 收信日 2027年立春',
      'mail.sampleBody': '「愿翻到这一页的你，依然保持自己的节气与步调，不被喧嚣催促。」',
      'mail.sampleSign': '—— 留给未来的自己 · 仅存本机沙盒',
      'mail.toLabel': '收件人：未来的自己',
      'mail.viaLabel': '本机沙盒封存 · 零云端同步',
      'mail.hint': '点击火漆封口拆阅示例信件',
      'mail.hintOpened': '再次点击重新封存信件',
      'faq.kicker': '常见问题 · Q&A',
      'faq.title': '下载前你可能关心的几个问题。',
      'faq.sub': '关于签名安装、隐私存储、天气定位与日常使用的清晰解答。',
      'faq.q1': '安装包是否经过 Apple 官方签名与公证？',
      'faq.a1': '是的。正式发行版已完成 Apple Developer ID 签名、Apple 公证（Notarization）并装订公证票据，将 Kairos.app 拖入「应用程序」后即可直接双击打开，无需额外终端命令，同时支持应用内安全签名自动更新。',
      'faq.q2': '我的待办、信件和印谱进度会上传服务器吗？',
      'faq.a2': '完全不会。知时没有账号系统、没有云同步、也没有任何埋点统计（详见 PrivacyInfo.xcprivacy）。所有待办、信件和岁时印谱进度都以本地文件形式保存在 macOS 应用沙盒内。',
      'faq.q3': '开着代理 / VPN 时，天气定位不准怎么办？',
      'faq.a3': '自动定位优先使用 macOS 原生 CoreLocation（不受代理影响），并在 GeoIP 兜底时校验本地时区以过滤远端节点。你也可以随时在「偏好设置 → 天气」中手动搜索指定城市，或完全隐藏天气。',
      'faq.q4': '如何移动台历位置，或避免误拖？',
      'faq.a4': '按住顶部的金属双钢圈即可自由拖动台历到屏幕任意角落；摆好位置后，在右键或状态栏菜单点击「锁定位置」，锁定后依然可以顺畅翻页、勾选待办与查看详情。',
      'faq.q5': '支持哪些 macOS 版本与芯片？占内存吗？',
      'faq.a5': '支持 macOS 14.0 Sonoma 及以上系统，GitHub Releases 分别提供原生 Apple Silicon（arm64）与 Intel（x86_64）独立安装包。纯 Swift + AppKit + Metal 原生编写，静止时几乎零 CPU 占用。',
      'faq.q6': '底部卡片可以切换回「每日 AI 事件」吗？',
      'faq.a6': '可以。默认底部卡片为「每日待办（无待办时自动展示离线节气日签）」；如果你希望追踪 PyTorch、Transformers 与 vLLM 官方发行记录，可在「偏好设置 → 外观 → 底部卡片」中一键切换。',
      'arch.kicker': '工程与隐私承诺',
      'arch.title': '像打磨实体器物一样写原生 macOS 软件。',
      'arch.v1': '零 Electron / 零 WebView，极低内存与电量占用',
      'arch.k2': '零第三方依赖',
      'arch.v2': '从天文节气算法到翻页网格全部原生手写',
      'arch.v3': '仅申请最小网络与可选天气位置权限，零埋点追踪',
      'arch.k4': '无障碍与键盘优先',
      'arch.v4': '全流程 Tab 导航、VoiceOver 播报、尊重减少动态效果',
      'arch.v5': '全部源码与离线材质烘焙脚本公开可审阅',
      'dl.title': '立即把知时放上你的 Mac 桌面',
      'dl.sub': '免费开源 · Apple 官方公证直装 · 支持 macOS 14.0 Sonoma 及以上',
      'dl.rec': '推荐 · M1–M4',
      'dl.go': '前往 GitHub Releases 下载 →',
      'dl.tipTitle': '已通过 Apple 官方公证，下载后直接拖入「应用程序」即可打开',
      'dl.tipDesc': '每个 DMG 与 ZIP 均经 Apple Developer ID 签名、Apple 公证并附带 SHA256 校验值；首次安装后还可在应用内直接接收并验证 Sparkle 自动更新。',
      'dl.copy': '复制',
      'dl.copied': '已复制 ✓',
      'foot.releases': '版本发布',
      'foot.changelog': '更新日志',
      'foot.issues': '问题反馈'
    },
    en: {
      'brand.name': 'Kairos',
      'nav.features': 'Features',
      'nav.theatre': 'Paper Theatre',
      'nav.prints': 'Seasonal Prints',
      'nav.labs': 'Weather & Menu Bar',
      'nav.faq': 'Q&A',
      'nav.download': 'Download',
      'nav.get': 'Get Free',
      'hero.badge': 'v0.6.8 · Apple Notarized · Native Metal · MIT Open Source',
      'hero.title1': 'A tactile A6 paper desk calendar,',
      'hero.title2': 'quietly resting on your Mac.',
      'hero.desc': 'Built to true 105×148 mm A6 proportions with offline-baked paper textures and Metal 3D page-turn physics. No sidebars, no noise—just Gregorian & Chinese lunar dates, atmospheric weather, daily to-dos, weekly paper theatre, and seasonal woodblock prints.',
      'hero.ctaDownload': 'Download for macOS',
      'hero.ctaGithub': 'View on GitHub',
      'hero.m1': 'Runtime dependencies',
      'hero.m2': 'Metal 3D page turns',
      'hero.m3': 'Local sandbox & zero tracking',
      'cal.today': 'Today',
      'cal.hint': '↑ Drag upward to flip in 3D · Check off to-dos · Click month or weather to preview',
      'paper.ivory': 'Ivory',
      'paper.graphite': 'Graphite',
      'paper.forest': 'Forest',
      'feat.kicker': 'Craft & Utility',
      'feat.title': 'Quiet by design, deeply rewarding every single day.',
      'feat.sub': 'None of the clutter of heavy calendar suites—just date, solar terms, weather, and daily focus at a glance.',
      'feat.c1.t': 'Daily To-Dos + Offline Almanac Fallback',
      'feat.c1.d': 'Toggle checkboxes directly on the paper face and carry over unfinished tasks from the past 7 days. Empty days automatically display offline 24 Solar Term pentads and 64 seasonal reflections.',
      'feat.c2.t': 'True A6 Proportions & Metal Physics',
      'feat.c2.d': '105×148 mm scale with physical millimeter ruler calibration. Real-time 3D curled mesh, paper backside, cast shadows, and a 10-turn gesture queue.',
      'feat.c3.t': 'Chinese Lunar & 24 Solar Terms',
      'feat.c3.d': 'Astronomical ecliptic solar term calculation, leap months, Heavenly Stems & Earthly Branches, festival seals, and holiday paper themes—100% offline.',
      'feat.c4.t': 'Pinned to Desktop · Smart Gestures',
      'feat.c4.d': 'Sits calmly above your wallpaper and below normal windows, or switches to window mode anytime. Gesture-phase aware to ignore accidental momentum.',
      'feat.c5.t': 'App Sandbox Privacy, Pure Native Speed',
      'feat.c5.d': 'Handcrafted in Swift 5 + AppKit + Metal under 6 MB. No accounts, no telemetry, full PrivacyInfo.xcprivacy compliance, and open-source under MIT.',
      'theatre.kicker': 'Paper Theatre',
      'theatre.title': 'Twelve months, twelve seven-act paper-cut stories.',
      'theatre.sub': 'Each day you turn advances the story by one quiet step. Scrub through the week or press Replay to watch the snow fox, paper boat, or full moon glide.',
      'theatre.s12': 'Dec · Snow Fox',
      'theatre.s3': 'Mar · Paper Boat',
      'theatre.s10': 'Oct · Moonrise',
      'theatre.play': 'Replay Week',
      'theatre.pause': 'Pause',
      'prints.kicker': 'Seasonal Woodblock Prints',
      'prints.title': 'Six solar-term seals per season, layered into 4K art.',
      'prints.sub': 'Stamp a vermilion seal on each solar term to reveal mountains, clouds, flora, and birds layer by layer. Complete all six seals to export a 3840×2160 wallpaper.',
      'prints.winter': 'Winter',
      'prints.spring': 'Spring',
      'prints.summer': 'Summer',
      'prints.autumn': 'Autumn',
      'prints.stamp': 'Stamp Solar Seal',
      'prints.complete': 'All 6 Seals Collected ✓',
      'prints.reset': 'Reset Demo',
      'prints.unlocked': 'Complete · 3840×2160 4K Wallpaper Unlocked',
      'labs.kicker': 'Interactive Sandbox',
      'labs.title': 'Sky tints on paper, and 8 native menu bar styles.',
      'labs.sub': 'Switch weather atmospheres and preview every monochrome template menu bar style in real time.',
      'labs.wxTitle': 'Atmospheric Weather Sheet',
      'labs.wxSub': 'Open-Meteo (no API key) · 31 past to 15 forecast days · 5-day strip',
      'labs.mbTitle': '8 Native Menu Bar Styles',
      'labs.mbSub': '18×18 pt vector template icons that auto-invert on light & dark wallpapers',
      'labs.mbToggle': 'Dark Menu Bar',
      'labs.mbToggleLight': 'Light Menu Bar',
      'wx.clear': 'Clear',
      'wx.rain': 'Rain',
      'wx.snow': 'Snow',
      'wx.cloud': 'Cloudy',
      'wx.live': 'Live',
      'mail.kicker': 'Local Letters',
      'mail.title': 'Write a private time-capsule letter to your future self.',
      'mail.desc': 'Up to 500 characters stored strictly in your local macOS sandbox—never synced to any cloud. When the delivery day arrives, a subtle seal appears on the paper.',
      'mail.sampleDate': 'Sent Dec 2026 · Arrives Beginning of Spring 2027',
      'mail.sampleBody': '“May you still move at your own season and rhythm, unhurried by the noise outside.”',
      'mail.sampleSign': '— To my future self · Stored locally only',
      'mail.toLabel': 'To: Future Self',
      'mail.viaLabel': 'Local Sandbox · Zero Cloud Sync',
      'mail.hint': 'Click the wax seal to unseal sample letter',
      'mail.hintOpened': 'Click again to reseal envelope',
      'faq.kicker': 'Frequently Asked Questions',
      'faq.title': 'Quick answers before you download.',
      'faq.sub': 'Clear details on macOS Gatekeeper, privacy, weather location, and daily use.',
      'faq.q1': 'Is Kairos signed and notarized by Apple?',
      'faq.a1': 'Yes. Official releases are signed with an Apple Developer ID certificate, notarized by Apple, and stapled. Drag Kairos.app into Applications and open it directly—no Terminal workarounds required, with signed Sparkle auto-updates built in.',
      'faq.q2': 'Do my to-dos, letters, or seasonal prints ever leave my Mac?',
      'faq.a2': 'Never. Kairos has no accounts, no cloud sync, and zero analytics or tracking (declared in PrivacyInfo.xcprivacy). All to-dos, time-capsule letters, and seasonal print progress stay strictly inside your local macOS App Sandbox.',
      'faq.q3': 'What if I use a VPN—will weather location stay accurate?',
      'faq.a3': 'Auto-location prioritizes native macOS CoreLocation (unaffected by VPNs) and validates local timezone on GeoIP fallback to reject distant exit nodes. You can also search and pin any city manually, or hide weather completely in Preferences.',
      'faq.q4': 'How do I move the desk calendar or prevent accidental drags?',
      'faq.a4': 'Drag the top metal binding rings to place Kairos anywhere on your desktop. Once positioned, choose “Lock Position” from the right-click or menu bar menu—you can still flip pages and check off to-dos smoothly while locked.',
      'faq.q5': 'Which macOS versions and Macs are supported?',
      'faq.a5': 'Kairos supports macOS 14.0 Sonoma and later, with separate native builds for Apple Silicon (arm64) and Intel (x86_64) on GitHub Releases. Built purely in Swift, AppKit, and Metal with near-zero idle CPU usage.',
      'faq.q6': 'Can I switch the bottom card back to “Daily AI Releases”?',
      'faq.a6': 'Yes. The default bottom card shows Daily To-Dos with offline Solar Term & seasonal note fallback. If you prefer official PyTorch, Transformers, and vLLM GitHub Releases, switch anytime under Preferences → Appearance → Bottom Card.',
      'arch.kicker': 'Engineering & Privacy',
      'arch.title': 'Native macOS craftsmanship built like a physical object.',
      'arch.v1': 'No Electron, no WebView—featherlight memory & battery footprint',
      'arch.k2': 'Zero Third-Party Dependencies',
      'arch.v2': 'From solar-term astronomy to 3D curl meshes, written purely in Swift',
      'arch.v3': 'Minimal network & optional coarse location only; zero analytics',
      'arch.k4': 'Keyboard & VoiceOver First',
      'arch.v4': 'Full Tab focus traversal, VoiceOver announcements, Reduce Motion support',
      'arch.v5': 'Full source code and offline texture baking scripts open under MIT',
      'dl.title': 'Place Kairos on your Mac desktop today',
      'dl.sub': 'Free & open source · Apple Notarized · macOS 14.0 Sonoma or later',
      'dl.rec': 'Recommended · M1–M4',
      'dl.go': 'Download on GitHub Releases →',
      'dl.tipTitle': 'Signed & Notarized by Apple — drag to Applications and open directly',
      'dl.tipDesc': 'Every DMG and ZIP is signed with an Apple Developer ID, notarized by Apple, and published with SHA256 checksums, plus built-in signed Sparkle auto-updates.',
      'dl.copy': 'Copy',
      'dl.copied': 'Copied ✓',
      'foot.releases': 'Releases',
      'foot.changelog': 'Changelog',
      'foot.issues': 'Issues'
    }
  };

  let currentLang = document.documentElement.dataset.lang || 'zh';
  const t = (key) => (I18N[currentLang] && I18N[currentLang][key]) || I18N.zh[key] || key;

  function applyI18n() {
    document.documentElement.lang = currentLang === 'zh' ? 'zh-Hans' : 'en';
    document.documentElement.dataset.lang = currentLang;
    document.title = currentLang === 'zh'
      ? '知时 Kairos — macOS 仿真 A6 纸质桌面台历'
      : 'Kairos (知时) — Tactile A6 Paper Desk Calendar for macOS';
    document.querySelectorAll('[data-i18n]').forEach((el) => {
      const val = t(el.dataset.i18n);
      if (val) el.textContent = val;
    });
    const brandSub = document.querySelector('.brand-sub');
    if (brandSub) brandSub.textContent = currentLang === 'zh' ? 'KAIROS' : '知时';
    renderCalendarSheets();
    renderTheatreUI();
    renderPrintTerms();
    renderWeatherLab();
    renderMenuBarLab();
    updateEnvelopeHint();
  }

  document.getElementById('langToggle').addEventListener('click', () => {
    currentLang = currentLang === 'zh' ? 'en' : 'zh';
    try { localStorage.setItem('kairos-lang', currentLang); } catch (_) {}
    applyI18n();
  });

  /* ========================================================================
     2. THEME MANAGER (FOLLOW SYSTEM BY DEFAULT + MANUAL TOGGLE)
     ======================================================================== */
  const mediaDark = window.matchMedia('(prefers-color-scheme: dark)');
  let manualPaper = false;
  let currentPaper = document.documentElement.dataset.theme === 'dark' ? 'graphite' : 'ivory';

  function setTheme(dark, persistPref) {
    document.documentElement.dataset.theme = dark ? 'dark' : 'light';
    if (persistPref) {
      document.documentElement.dataset.themePref = persistPref;
      try { localStorage.setItem('kairos-theme', persistPref); } catch (_) {}
    }
    if (!manualPaper) {
      currentPaper = dark ? 'graphite' : 'ivory';
      syncPaperSwatches();
      renderCalendarSheets();
    }
    drawTheatreCanvas();
    drawPrintCanvas();
  }

  mediaDark.addEventListener('change', (e) => {
    if ((document.documentElement.dataset.themePref || 'system') === 'system') {
      setTheme(e.matches, null);
    }
  });

  document.getElementById('themeToggle').addEventListener('click', () => {
    const isDark = document.documentElement.dataset.theme === 'dark';
    setTheme(!isDark, !isDark ? 'dark' : 'light');
  });

  /* ========================================================================
     3. NATIVE-GRADE WEBGL 3D CYLINDRICAL PAGE CURL & TWIN-RING CALENDAR
     ======================================================================== */
  const todayDate = new Date();
  todayDate.setHours(12, 0, 0, 0);
  let viewDate = new Date(todayDate.getTime());

  const dateKey = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  const addDays = (d, n) => { const c = new Date(d.getTime()); c.setDate(c.getDate() + n); return c; };

  const todoMap = new Map();
  todoMap.set(dateKey(todayDate), [
    { id: 1, zh: '向上拖拽体验真 3D 卷页', en: 'Drag upward for real 3D curl', done: false },
    { id: 2, zh: '点此复选框直接打勾', en: 'Click checkbox right on paper', done: true }
  ]);

  const DAILY_NOTES = [
    { zhTag: '知时 · 冬签', enTag: 'Winter Note', zh: '安静地完成一件小事，胜过宏大却未动笔的蓝图。', en: 'Quietly finishing one small thing beats an untouched grand blueprint.', zhSub: '冬季日签 · 笃行致远', enSub: 'Seasonal reflection · Offline' },
    { zhTag: '知时 · 冬签', enTag: 'Winter Note', zh: '把脑子里盘旋的琐事写上纸面，心里立刻轻一半。', en: 'Write swirling thoughts onto paper and feel your mind lighten.', zhSub: '冬季日签 · 外化减负', enSub: 'Seasonal reflection · Offline' },
    { zhTag: '知时 · 冬签', enTag: 'Winter Note', zh: '纸页翻过一页又一页，踏实走过的日子都会算数。', en: 'Page by page, every steady day you walk truly counts.', zhSub: '冬季日签 · 岁月有痕', enSub: 'Seasonal reflection · Offline' },
    { zhTag: '节气 · 岁时', enTag: 'Solar Note', zh: '不必一口气跨过整个冬天，先过好热乎乎的今天。', en: 'No need to cross all of winter at once—just live today warmly.', zhSub: '岁时日签 · 踏实当下', enSub: 'Almanac reflection · Offline' },
    { zhTag: '知时 · 日签', enTag: 'Daily Note', zh: '一次只做一件事，是对时间最体面的尊重。', en: 'Doing one thing at a time is the kindest respect for time.', zhSub: '日常日签 · 制心一处', enSub: 'Daily reflection · Offline' }
  ];

  const MONTHS_ZH = ['一月', '二月', '三月', '四月', '五月', '六月', '七月', '八月', '九月', '十月', '十一月', '十二月'];
  const MONTHS_EN = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
  const WEEKDAYS_ZH = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];
  const WEEKDAYS_EN = ['SUNDAY', 'MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY', 'SATURDAY'];
  const LUNAR_DAYS = ['', '初一', '初二', '初三', '初四', '初五', '初六', '初七', '初八', '初九', '初十',
    '十一', '十二', '十三', '十四', '十五', '十六', '十七', '十八', '十九', '二十',
    '廿一', '廿二', '廿三', '廿四', '廿五', '廿六', '廿七', '廿八', '廿九', '三十'];

  function getLunarInfo(d) {
    try {
      const fmt = new Intl.DateTimeFormat('zh-CN-u-ca-chinese', { month: 'long', day: 'numeric' });
      const parts = fmt.formatToParts(d);
      const m = parts.find((p) => p.type === 'month')?.value || '冬月';
      const dayNum = parseInt(parts.find((p) => p.type === 'day')?.value || '1', 10);
      const dayStr = LUNAR_DAYS[dayNum] || `${dayNum}`;
      const badge = (d.getMonth() === 0 && d.getDate() === 1) ? (currentLang === 'zh' ? '元旦' : 'New Year')
        : (d.getMonth() === 11 && d.getDate() === 25) ? (currentLang === 'zh' ? '圣诞' : 'Xmas')
        : (d.getMonth() === 11 && d.getDate() === 22) ? (currentLang === 'zh' ? '冬至' : 'Solstice') : null;
      return { short: `${m}${dayStr}`, badge };
    } catch (_) {
      return { short: '冬月廿十', badge: null };
    }
  }

  const PAPER_PALETTES = {
    ivory: {
      paper: '#faf9f5', edge: '#e3dfd3', ink: '#222b29', num: '#17201e',
      muted: '#5e685f', accent: '#4d6c57', cardFill: 'rgba(235,236,231,0.78)',
      line: 'rgba(65,79,62,0.14)', pillBg: 'rgba(166,70,51,0.13)', pillFg: '#a64633', dark: false
    },
    graphite: {
      paper: '#313934', edge: '#242926', ink: '#edf1e6', num: '#f4f6ea',
      muted: '#b7c0b4', accent: '#b3cb99', cardFill: 'rgba(65,75,66,0.58)',
      line: 'rgba(220,226,216,0.14)', pillBg: 'rgba(179,203,153,0.18)', pillFg: '#b3cb99', dark: true
    },
    forest: {
      paper: '#124332', edge: '#0d3128', ink: '#f3f3df', num: '#fffbed',
      muted: '#c2d2b8', accent: '#ead29a', cardFill: 'rgba(33,76,62,0.62)',
      line: 'rgba(225,202,145,0.24)', pillBg: 'rgba(234,210,154,0.20)', pillFg: '#ead29a', dark: true
    }
  };

  // Preload baked paper stocks and twin-ring sprite sheet
  const loadedAssets = { ivory: null, graphite: null, forest: null, ring: null };
  function loadAsset(key, src) {
    const img = new Image();
    img.onload = () => {
      loadedAssets[key] = img;
      if (key === 'ring') drawFrontRingsLayer();
      renderCalendarSheets();
    };
    img.src = src;
  }
  loadAsset('ivory', './assets/ivory.png');
  loadAsset('graphite', './assets/graphite.png');
  loadAsset('forest', './assets/forest.png');
  loadAsset('ring', './assets/ring.png');

  const calendarStage = document.getElementById('calendarStage');
  const sceneBaseCanvas = document.getElementById('sceneBaseCanvas');
  const sceneBaseCtx = sceneBaseCanvas.getContext('2d');
  const flipWebGLCanvas = document.getElementById('flipWebGLCanvas');
  const ringsFrontCanvas = document.getElementById('ringsFrontCanvas');
  const ringsFrontCtx = ringsFrontCanvas.getContext('2d');
  const paperHotspots = document.getElementById('paperHotspots');
  const calOverlay = document.getElementById('calOverlay');
  const calOverlayCard = document.getElementById('calOverlayCard');
  const dragHint = document.getElementById('dragHint');

  const webglFlip = new WebGLPaperFlip(flipWebGLCanvas);
  const offscreenPage = document.createElement('canvas');
  offscreenPage.width = DESIGN.paperWidth * 2;
  offscreenPage.height = DESIGN.sheetHeight * 2;
  const offscreenCtx = offscreenPage.getContext('2d');

  function effectivePaperFor(d) {
    if (!manualPaper && d.getMonth() === 11 && d.getDate() === 25) return 'forest';
    return currentPaper;
  }

  function wrapCanvasText(ctx, text, x, y, maxWidth, lineHeight, maxLines) {
    const isAscii = /^[\x00-\x7F\s—–“”‘’]+$/.test(text);
    const tokens = isAscii ? text.split(/(\s+)/) : Array.from(text);
    let line = '';
    let row = 0;
    for (let i = 0; i < tokens.length; i++) {
      const tok = tokens[i];
      const test = line + tok;
      if (ctx.measureText(test).width > maxWidth && line.trim().length > 0) {
        if (row + 1 >= maxLines) {
          ctx.fillText(line.trimEnd().slice(0, -1) + '…', x, y + row * lineHeight);
          return;
        }
        ctx.fillText(line.trimEnd(), x, y + row * lineHeight);
        line = tok.trimStart();
        row++;
      } else {
        line = test;
      }
    }
    if (line.trim()) ctx.fillText(line.trimEnd(), x, y + row * lineHeight);
  }

  function paintPageToCanvas(canvas, d, paperKey, punchHoles = true) {
    const ctx = canvas.getContext('2d');
    const scale = 2;
    const W = DESIGN.paperWidth;
    const H = DESIGN.sheetHeight;
    const pal = PAPER_PALETTES[paperKey] || PAPER_PALETTES.ivory;

    ctx.save();
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    ctx.scale(scale, scale);

    // Clip rounded paper sheet
    drawRoundedRectPath(ctx, 0, 0, W, H, DESIGN.paperCorner);
    ctx.save();
    ctx.clip();

    // Real baked paper texture
    const stock = loadedAssets[paperKey];
    if (stock && stock.complete && stock.naturalWidth) {
      ctx.drawImage(stock, 0, 0, W, H);
    } else {
      ctx.fillStyle = pal.paper;
      ctx.fillRect(0, 0, W, H);
    }

    // Subtle paper edge highlight
    ctx.strokeStyle = pal.dark ? 'rgba(255,255,255,0.06)' : 'rgba(34,43,41,0.08)';
    ctx.lineWidth = 1;
    drawRoundedRectPath(ctx, 0.5, 0.5, W - 1, H - 1, DESIGN.paperCorner);
    ctx.stroke();

    const isToday = dateKey(d) === dateKey(todayDate);
    const lunar = getLunarInfo(d);
    const wd = d.getDay();
    const sans = '-apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", sans-serif';

    // 1. Masthead
    const monthTitle = currentLang === 'zh' ? MONTHS_ZH[d.getMonth()] : MONTHS_EN[d.getMonth()];
    ctx.font = `600 22px ${sans}`;
    ctx.fillStyle = pal.ink;
    ctx.textBaseline = 'alphabetic';
    ctx.textAlign = 'left';
    ctx.fillText(monthTitle, 24, 57);
    const monthW = ctx.measureText(monthTitle).width;

    // Subtle chevron next to month
    ctx.strokeStyle = pal.muted;
    ctx.lineWidth = 1.4;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.beginPath();
    ctx.moveTo(24 + monthW + 7, 48.5);
    ctx.lineTo(24 + monthW + 10.5, 52);
    ctx.lineTo(24 + monthW + 14, 48.5);
    ctx.stroke();

    // Right English month/year & today indicator
    ctx.textAlign = 'right';
    ctx.font = `600 10.5px ${sans}`;
    ctx.fillStyle = pal.muted;
    ctx.fillText(`${MONTHS_EN[d.getMonth()]}  ${d.getFullYear()}`, W - 24, 44);
    ctx.font = `600 10px ${sans}`;
    ctx.fillStyle = pal.accent;
    if (isToday) {
      const tLabel = currentLang === 'zh' ? '今日' : 'TODAY';
      const lw = ctx.measureText(tLabel).width;
      ctx.beginPath();
      ctx.arc(W - 24 - lw - 6, 55.5, 1.9, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillText(tLabel, W - 24, 59);
    } else {
      ctx.fillText(currentLang === 'zh' ? '↩ 回到今天' : '↩ Today', W - 24, 59);
    }

    // Masthead hairline
    ctx.strokeStyle = pal.line;
    ctx.lineWidth = 0.75;
    ctx.beginPath();
    ctx.moveTo(24, 74);
    ctx.lineTo(W - 24, 74);
    ctx.stroke();

    // 2. Hero Solar Centerpiece
    const eyebrow = currentLang === 'zh'
      ? `${WEEKDAYS_ZH[wd]}  ·  ${lunar.badge || WEEKDAYS_EN[wd]}`
      : `${WEEKDAYS_EN[wd]}${lunar.badge ? '  ·  ' + lunar.badge : ''}`;
    ctx.textAlign = 'center';
    ctx.font = `500 12.5px ${sans}`;
    ctx.fillStyle = pal.accent;
    ctx.fillText(eyebrow, W / 2, 114);

    ctx.font = `700 140px ${sans}`;
    ctx.fillStyle = pal.num;
    ctx.fillText(String(d.getDate()).padStart(2, '0'), W / 2, 246);

    // 3. Dual-Info Folio: Lunar (left) & Weather (right)
    ctx.strokeStyle = pal.line;
    ctx.lineWidth = 0.75;
    ctx.beginPath();
    ctx.moveTo(24, 286);
    ctx.lineTo(W - 24, 286);
    ctx.moveTo(W / 2, 298);
    ctx.lineTo(W / 2, 344);
    ctx.stroke();

    ctx.textAlign = 'left';
    ctx.font = `600 16px ${sans}`;
    ctx.fillStyle = pal.ink;
    ctx.fillText(lunar.short, 24, 319);
    if (lunar.badge) {
      const lw = ctx.measureText(lunar.short).width;
      ctx.font = `600 9.5px ${sans}`;
      const bw = ctx.measureText(lunar.badge).width + 10;
      if (24 + lw + 6 + bw <= 160) {
        drawRoundedRectPath(ctx, 24 + lw + 6, 305.5, bw, 16, 4.5);
        ctx.fillStyle = pal.pillBg;
        ctx.fill();
        ctx.fillStyle = pal.pillFg;
        ctx.textAlign = 'center';
        ctx.fillText(lunar.badge, 24 + lw + 6 + bw / 2, 316.5);
        ctx.textAlign = 'left';
      }
    }
    ctx.font = `400 10.5px ${sans}`;
    ctx.fillStyle = pal.muted;
    ctx.fillText(currentLang === 'zh' ? '丙午马年 · 农历' : 'Lunar Almanac', 24, 340);

    const wxTemps = [
      { ic: '☀', cur: '2°C', condZh: '晴', condEn: 'Clear', range: '-2°/5°' },
      { ic: '⛅', cur: '5°C', condZh: '多云', condEn: 'Cloudy', range: '0°/7°' },
      { ic: '🌧', cur: '7°C', condZh: '小雨', condEn: 'Rain', range: '3°/9°' },
      { ic: '❄', cur: '0°C', condZh: '小雪', condEn: 'Snow', range: '-4°/1°' }
    ];
    const wx = wxTemps[Math.abs(d.getDate()) % wxTemps.length];
    ctx.font = `600 15.5px ${sans}`;
    ctx.fillStyle = pal.accent;
    ctx.fillText(wx.ic, 182, 318);
    ctx.fillStyle = pal.ink;
    ctx.fillText(wx.cur, 203, 319);
    const curW = ctx.measureText(wx.cur).width;
    ctx.font = `500 11.5px ${sans}`;
    ctx.fillStyle = pal.muted;
    ctx.fillText(currentLang === 'zh' ? wx.condZh : wx.condEn, 203 + curW + 6, 318);

    ctx.font = `400 10.5px ${sans}`;
    ctx.fillStyle = pal.muted;
    ctx.fillText(currentLang === 'zh' ? '上海' : 'Shanghai', 182, 340);
    ctx.textAlign = 'right';
    ctx.fillText(wx.range, W - 24, 340);
    ctx.textAlign = 'left';

    // 4. Bottom Card: Daily To-Do OR Offline Almanac Note
    const cardX = 18, cardY = 366, cardW = W - 36, cardH = 88;
    drawRoundedRectPath(ctx, cardX, cardY, cardW, cardH, 13);
    ctx.fillStyle = pal.cardFill;
    ctx.fill();
    ctx.strokeStyle = pal.line;
    ctx.lineWidth = 0.85;
    ctx.stroke();

    const todos = todoMap.get(dateKey(d)) || [];
    if (todos.length > 0) {
      const doneCount = todos.filter((x) => x.done).length;
      const headLeft = currentLang === 'zh' ? (isToday ? '今日待办' : '待办计划') : (isToday ? 'Today To-Do' : 'To-Do');
      const headRight = doneCount === todos.length
        ? (currentLang === 'zh' ? '全部完成 ✓' : 'All done ✓')
        : `${doneCount}/${todos.length}`;
      ctx.font = `600 10.5px ${sans}`;
      ctx.fillStyle = pal.accent;
      ctx.fillText(headLeft, 30, 385);
      ctx.textAlign = 'right';
      ctx.fillStyle = doneCount === todos.length ? pal.accent : pal.muted;
      ctx.fillText(headRight, cardX + cardW - 12, 385);
      ctx.textAlign = 'left';

      todos.slice(0, 3).forEach((item, idx) => {
        const rowY = 392 + idx * 18.5;
        const boxX = 30, boxY = rowY + 3.5, boxR = 5.5;
        ctx.save();
        if (item.done) {
          ctx.fillStyle = pal.accent;
          ctx.beginPath();
          ctx.arc(boxX + boxR, boxY + boxR, boxR, 0, Math.PI * 2);
          ctx.fill();
          ctx.strokeStyle = pal.dark ? pal.paper : '#fbf9ef';
          ctx.lineWidth = 1.4;
          ctx.lineCap = 'round';
          ctx.lineJoin = 'round';
          ctx.beginPath();
          ctx.moveTo(boxX + 3, boxY + 5.7);
          ctx.lineTo(boxX + 4.9, boxY + 7.7);
          ctx.lineTo(boxX + 8.3, boxY + 3.6);
          ctx.stroke();
        } else {
          ctx.strokeStyle = pal.accent;
          ctx.lineWidth = 1.2;
          ctx.beginPath();
          ctx.arc(boxX + boxR, boxY + boxR, boxR - 0.5, 0, Math.PI * 2);
          ctx.stroke();
        }
        ctx.restore();

        const label = currentLang === 'zh' ? item.zh : item.en;
        ctx.font = `${item.done ? '400' : '500'} 12px ${sans}`;
        ctx.fillStyle = item.done ? pal.muted : pal.ink;
        ctx.fillText(label, 47, rowY + 13);
        if (item.done) {
          const tw = Math.min(255, ctx.measureText(label).width);
          ctx.strokeStyle = pal.muted;
          ctx.lineWidth = 0.9;
          ctx.beginPath();
          ctx.moveTo(47, rowY + 9);
          ctx.lineTo(47 + tw, rowY + 9);
          ctx.stroke();
        }
      });
    } else {
      const note = DAILY_NOTES[Math.abs(d.getDate() + d.getMonth() * 3) % DAILY_NOTES.length];
      ctx.font = `600 10.5px ${sans}`;
      ctx.fillStyle = pal.accent;
      ctx.fillText(currentLang === 'zh' ? note.zhTag : note.enTag, 30, 386);
      ctx.textAlign = 'right';
      ctx.fillStyle = pal.muted;
      ctx.fillText(currentLang === 'zh' ? '+ 记待办' : '+ Add To-Do', cardX + cardW - 12, 386);
      ctx.textAlign = 'left';

      ctx.font = `500 13px ${sans}`;
      ctx.fillStyle = pal.ink;
      wrapCanvasText(ctx, currentLang === 'zh' ? note.zh : note.en, 30, 408, 280, 17.5, 2);
      ctx.font = `400 10px ${sans}`;
      ctx.fillStyle = pal.muted;
      ctx.fillText(currentLang === 'zh' ? note.zhSub : note.enSub, 30, 444);
    }

    ctx.restore(); // end paper clip

    // 5. Punch the 12 real binding holes right through the sheet!
    if (punchHoles) {
      drawPunchedHoles(ctx, pal.dark, true);
    }
    ctx.restore();
  }

  function drawFrontRingsLayer() {
    ringsFrontCtx.save();
    ringsFrontCtx.setTransform(1, 0, 0, 1, 0, 0);
    ringsFrontCtx.clearRect(0, 0, ringsFrontCanvas.width, ringsFrontCanvas.height);
    ringsFrontCtx.scale(2, 2);
    drawWireHalf(ringsFrontCtx, loadedAssets.ring, false);
    ringsFrontCtx.restore();
  }

  const baseSheetCanvas = document.createElement('canvas');
  baseSheetCanvas.width = DESIGN.paperWidth * 2;
  baseSheetCanvas.height = DESIGN.sheetHeight * 2;

  function drawBaseScene(baseDay) {
    const pal = PAPER_PALETTES[effectivePaperFor(baseDay)] || PAPER_PALETTES.ivory;
    paintPageToCanvas(baseSheetCanvas, baseDay, effectivePaperFor(baseDay), true);

    const ctx = sceneBaseCtx;
    ctx.save();
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, sceneBaseCanvas.width, sceneBaseCanvas.height);
    ctx.scale(2, 2);

    // 1. Rear steel ring halves (behind the paper, visible through the 12 punched holes!)
    drawWireHalf(ctx, loadedAssets.ring, true);

    // 2. Subtle lower paper stack edges at the very bottom (matches PaperPainter.swift)
    ctx.save();
    ctx.translate(DESIGN.paperOriginX, DESIGN.paperOriginY);
    for (let i = 2; i >= 1; i--) {
      const yOff = i * 1.5;
      drawRoundedRectPath(ctx, 0.5, yOff, DESIGN.paperWidth - 1, DESIGN.sheetHeight, DESIGN.paperCorner);
      ctx.fillStyle = pal.edge;
      ctx.fill();
    }
    // 3. Top static / under paper sheet (with punched holes revealing rear rings!)
    ctx.drawImage(baseSheetCanvas, 0, 0, DESIGN.paperWidth, DESIGN.sheetHeight);
    ctx.restore();

    ctx.restore();
  }

  function renderHotspots() {
    const isToday = dateKey(viewDate) === dateKey(todayDate);
    const todos = todoMap.get(dateKey(viewDate)) || [];
    let html = `
      <button type="button" class="a6-hotspot" data-open="month" aria-label="Month picker"
        style="left:18px;top:34px;width:112px;height:32px;"></button>
      <button type="button" class="a6-hotspot" data-open="weather" aria-label="Weather detail"
        style="left:18px;top:286px;width:304px;height:68px;"></button>`;
    if (!isToday) {
      html += `<button type="button" class="a6-hotspot" data-go="today" aria-label="Back to today"
        style="left:232px;top:46px;width:92px;height:22px;"></button>`;
    }
    todos.slice(0, 3).forEach((item, idx) => {
      const rowY = 392 + idx * 18.5;
      html += `<button type="button" class="a6-hotspot a6-hotspot-check" data-todo-id="${item.id}" data-day="${dateKey(viewDate)}"
        aria-label="Toggle todo" style="left:24px;top:${rowY}px;width:292px;height:18px;"></button>`;
    });
    paperHotspots.innerHTML = html;
  }

  function renderCalendarSheets() {
    drawFrontRingsLayer();
    drawBaseScene(viewDate);
    renderHotspots();
  }

  // Flip State Machine (1:1 with PageTurnEngine + PaperFlipView)
  let flipState = {
    active: false,
    direction: 1,
    progress: 0,
    target: null,
    bias: 0.78,
    velocity: 0,
    lastTime: 0,
    settling: false,
    settleFrom: 0,
    settleTo: 0,
    settleStart: 0,
    settleDuration: 0.6,
    settleVelocity: 0,
    commit: false,
    targetDay: null,
    rafId: null,
  };

  function startFlipSession(direction, bias = 0.78) {
    const targetDay = addDays(viewDate, direction);
    const frontDay = direction > 0 ? viewDate : targetDay;
    const baseDay = direction > 0 ? targetDay : viewDate;
    const frontPaper = effectivePaperFor(frontDay);

    paintPageToCanvas(offscreenPage, frontDay, frontPaper, true);
    webglFlip.uploadPage(offscreenPage, frontPaper, loadedAssets[frontPaper]);
    drawBaseScene(baseDay);

    flipState.active = true;
    flipState.direction = direction;
    flipState.targetDay = targetDay;
    flipState.bias = bias;
    flipState.progress = direction > 0 ? 0 : 1;
    flipState.target = null;
    flipState.settling = false;
    flipState.velocity = 0;
    flipState.lastTime = performance.now() / 1000;

    paperHotspots.style.display = 'none';
    flipWebGLCanvas.hidden = false;
    webglFlip.draw(flipState.progress, flipState.bias);
    dragHint.classList.add('faded');
  }

  function finishFlipSession() {
    cancelAnimationFrame(flipState.rafId);
    flipState.rafId = null;
    if (flipState.commit && flipState.targetDay) {
      viewDate = flipState.targetDay;
    }
    flipState.active = false;
    flipState.settling = false;
    flipState.target = null;
    drawBaseScene(viewDate);
    renderHotspots();
    flipWebGLCanvas.hidden = true;
    webglFlip.clear();
    paperHotspots.style.display = '';
  }

  function tickFlip(nowMs) {
    const now = nowMs / 1000;
    if (!flipState.active) return;

    if (flipState.settling) {
      const tNorm = (now - flipState.settleStart) / flipState.settleDuration;
      if (tNorm < 1) {
        const frac = PageMotion.fraction(tNorm, flipState.settleVelocity);
        flipState.progress = flipState.settleFrom + (flipState.settleTo - flipState.settleFrom) * frac;
        webglFlip.draw(flipState.progress, flipState.bias);
        flipState.rafId = requestAnimationFrame(tickFlip);
      } else {
        flipState.progress = flipState.settleTo;
        webglFlip.draw(flipState.progress, flipState.bias);
        finishFlipSession();
      }
      return;
    }

    if (flipState.target !== null) {
      const elapsed = Math.max(0.001, now - flipState.lastTime);
      const next = PageMotion.follow(flipState.progress, flipState.target, elapsed);
      flipState.velocity = (next - flipState.progress) / elapsed;
      flipState.progress = next;
      flipState.lastTime = now;
      webglFlip.draw(flipState.progress, flipState.bias);
      if (Math.abs(flipState.target - next) > 0.0005) {
        flipState.rafId = requestAnimationFrame(tickFlip);
      } else {
        flipState.rafId = null;
      }
    }
  }

  function settleFlip(commit) {
    flipState.commit = commit;
    flipState.settling = true;
    flipState.target = null;
    flipState.settleFrom = flipState.progress;
    flipState.settleTo = commit
      ? (flipState.direction > 0 ? 1 : 0)
      : (flipState.direction > 0 ? 0 : 1);
    const dist = Math.abs(flipState.settleTo - flipState.settleFrom);
    flipState.settleDuration = PageMotion.duration(dist, !commit, 0);
    flipState.settleStart = performance.now() / 1000;
    const signedDist = flipState.settleTo - flipState.settleFrom;
    flipState.settleVelocity = Math.abs(signedDist) > 0.001
      ? (flipState.velocity * flipState.settleDuration) / signedDist
      : 0;
    cancelAnimationFrame(flipState.rafId);
    flipState.rafId = requestAnimationFrame(tickFlip);
  }

  function animateFlip(direction, bias = 0.78) {
    if (flipState.active) return;
    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    if (reduced || !webglFlip.supported) {
      viewDate = addDays(viewDate, direction);
      renderCalendarSheets();
      return;
    }
    startFlipSession(direction, bias);
    settleFlip(true);
  }

  // Pointer Drag Tracking on the A6 Calendar Stage (works even when drag starts over weather/todo hotspots!)
  let dragState = null;
  let lastDragEndTime = 0;

  calendarStage.addEventListener('pointerdown', (e) => {
    if (flipState.active || !calOverlay.hidden) return;
    if (e.target.closest('.a6-overlay')) return;
    const rect = calendarStage.getBoundingClientRect();
    const bias = Math.max(-1, Math.min(1, ((e.clientX - rect.left) - rect.width / 2) / (rect.width * 0.4)));
    dragState = {
      id: e.pointerId,
      startX: e.clientX,
      startY: e.clientY,
      bias,
      moved: false,
      direction: 1,
      rawProgress: 0,
    };
  });

  calendarStage.addEventListener('pointermove', (e) => {
    if (!dragState || e.pointerId !== dragState.id) return;
    const dy = dragState.startY - e.clientY;
    const dx = dragState.startX - e.clientX;
    const metric = dy + dx * 0.42;
    if (!dragState.moved && Math.hypot(dx, dy) > 8) {
      dragState.moved = true;
      calendarStage.classList.add('dragging');
      try { calendarStage.setPointerCapture(e.pointerId); } catch (_) {}
      dragState.direction = metric >= 0 ? 1 : -1;
      if (webglFlip.supported) {
        startFlipSession(dragState.direction, dragState.bias);
      }
    }
    if (!dragState.moved || !flipState.active) return;
    const disp = dragState.direction > 0 ? Math.max(0, metric) : Math.max(0, -metric);
    const p = PageGeometry.resistantProgress(disp, 220);
    dragState.rawProgress = p;
    flipState.target = dragState.direction > 0 ? p : 1 - p;
    if (!flipState.rafId) {
      flipState.lastTime = performance.now() / 1000;
      flipState.rafId = requestAnimationFrame(tickFlip);
    }
  });

  function endDrag(e) {
    if (!dragState || e.pointerId !== dragState.id) return;
    calendarStage.classList.remove('dragging');
    const st = dragState;
    dragState = null;
    if (!st.moved || !flipState.active) return;
    lastDragEndTime = performance.now();
    const commit = st.rawProgress > 0.24;
    settleFlip(commit);
  }
  calendarStage.addEventListener('pointerup', endDrag);
  calendarStage.addEventListener('pointercancel', endDrag);

  // Interactive Hotspot Delegation
  paperHotspots.addEventListener('click', (e) => {
    if (performance.now() - lastDragEndTime < 260) return;
    const todoBtn = e.target.closest('[data-todo-id]');
    if (todoBtn) {
      e.stopPropagation();
      const id = Number(todoBtn.dataset.todoId);
      const list = todoMap.get(todoBtn.dataset.day) || [];
      const item = list.find((x) => x.id === id);
      if (item) {
        item.done = !item.done;
        renderCalendarSheets();
      }
      return;
    }
    if (e.target.closest('[data-go="today"]')) {
      e.stopPropagation();
      viewDate = new Date(todayDate.getTime());
      renderCalendarSheets();
      return;
    }
    const openEl = e.target.closest('[data-open]');
    if (openEl) {
      e.stopPropagation();
      if (openEl.dataset.open === 'month') openMonthOverlay();
      if (openEl.dataset.open === 'weather') openWeatherOverlay();
    }
  });

  function openMonthOverlay() {
    const y = viewDate.getFullYear();
    const m = viewDate.getMonth();
    const first = new Date(y, m, 1);
    const startOffset = (first.getDay() + 6) % 7;
    const start = new Date(y, m, 1 - startOffset);
    const wds = currentLang === 'zh' ? ['一', '二', '三', '四', '五', '六', '日'] : ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    let cells = wds.map((w) => `<div class="ov-wd">${w}</div>`).join('');
    for (let i = 0; i < 35; i++) {
      const d = addDays(start, i);
      const active = dateKey(d) === dateKey(viewDate) ? 'active' : '';
      const muted = d.getMonth() !== m ? 'muted' : '';
      cells += `<button type="button" class="ov-day ${active} ${muted}" data-pick="${dateKey(d)}">${d.getDate()}</button>`;
    }
    calOverlayCard.innerHTML = `
      <div class="ov-head">
        <span>${y}${currentLang === 'zh' ? ' 年 ' + (m + 1) + ' 月' : ' · ' + MONTHS_EN[m]}</span>
        <button type="button" class="ov-close" id="ovClose" aria-label="Close">✕</button>
      </div>
      <div class="ov-grid">${cells}</div>`;
    calOverlay.hidden = false;
  }

  function openWeatherOverlay() {
    const isZh = currentLang === 'zh';
    calOverlayCard.innerHTML = `
      <div class="ov-head">
        <span>📍 ${isZh ? '上海 · 中国' : 'Shanghai · China'}</span>
        <button type="button" class="ov-close" id="ovClose" aria-label="Close">✕</button>
      </div>
      <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:12px;">
        <div>
          <div style="font-size:36px;font-weight:300;line-height:1;">2°<span style="font-size:13px;opacity:0.6">C</span></div>
          <div style="font-size:12px;color:var(--muted);margin-top:4px;">${isZh ? '晴 · 体感偏冷 · 低 -2° / 高 5°' : 'Clear · Feels chilly · -2° / 5°'}</div>
        </div>
        <div style="font-size:34px;">☀️</div>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;font-size:12px;">
        <div class="wx-tile"><div class="wx-tile-top"><span>${isZh ? '相对湿度' : 'Humidity'}</span><span class="wx-tile-cue">${isZh ? '偏干' : 'Dry'}</span></div><div class="wx-tile-val">42%</div></div>
        <div class="wx-tile"><div class="wx-tile-top"><span>${isZh ? '风速' : 'Wind'}</span><span class="wx-tile-cue">${isZh ? '微风' : 'Breeze'}</span></div><div class="wx-tile-val">12 km/h</div></div>
      </div>`;
    calOverlay.hidden = false;
  }

  calOverlay.addEventListener('click', (e) => {
    if (e.target === calOverlay || e.target.id === 'ovClose') {
      calOverlay.hidden = true;
      return;
    }
    const pick = e.target.closest('[data-pick]');
    if (pick) {
      const [yy, mm, dd] = pick.dataset.pick.split('-').map(Number);
      viewDate = new Date(yy, mm - 1, dd, 12);
      calOverlay.hidden = true;
      renderCalendarSheets();
    }
  });

  document.getElementById('btnPrevDay').addEventListener('click', () => animateFlip(-1));
  document.getElementById('btnNextDay').addEventListener('click', () => animateFlip(1));
  document.getElementById('btnToday').addEventListener('click', () => {
    if (flipState.active) return;
    viewDate = new Date(todayDate.getTime());
    renderCalendarSheets();
  });

  calendarStage.addEventListener('keydown', (e) => {
    if (e.key === 'ArrowRight' || e.key === 'ArrowUp') { e.preventDefault(); animateFlip(1); }
    if (e.key === 'ArrowLeft' || e.key === 'ArrowDown') { e.preventDefault(); animateFlip(-1); }
    if (e.key === 'Escape') calOverlay.hidden = true;
  });

  function syncPaperSwatches() {
    document.querySelectorAll('.swatch').forEach((btn) => {
      btn.classList.toggle('active', btn.dataset.paper === currentPaper);
    });
  }
  document.querySelectorAll('.swatch').forEach((btn) => {
    btn.addEventListener('click', () => {
      if (flipState.active) return;
      manualPaper = true;
      currentPaper = btn.dataset.paper;
      syncPaperSwatches();
      renderCalendarSheets();
    });
  });

  /* ========================================================================
     4. INTERACTIVE PAPER THEATRE (CANVAS 7-ACT STORY)
     ======================================================================== */
  const STORIES = {
    12: {
      zh: ['踏出小径', '雪地留痕', '越过雪坡', '停下听风', '看见屋顶', '窗灯亮起', '到家了'],
      en: ['Stepping onto the trail', 'Pawprints in fresh snow', 'Crossing the ridge', 'Pausing to hear the wind', 'A rooftop in sight', 'Window lamp glows', 'Home at last'],
      skyLight: ['#dce7ee', '#f5f2ea'], skyDark: ['#182630', '#24343e'],
      hillBack: ['#8fa8b5', '#2a414f'], hillFront: ['#c2d3dc', '#385261'], accent: '#e88b58'
    },
    3: {
      zh: ['山脚下放一只纸船', '顺流去找一盏灯', '风起，船头抬起', '云影在脚下', '过了浅滩', '灯塔亮了', '晚安，纸船靠岸了'],
      en: ['Launching a paper boat', 'Drifting toward a light', 'Wind lifts the bow', 'Clouds mirrored below', 'Past the shallow bend', 'The lighthouse awakens', 'Goodnight, safely ashore'],
      skyLight: ['#e4efe8', '#f8f3e6'], skyDark: ['#1a2c2b', '#263a35'],
      hillBack: ['#87a99b', '#2a4741'], hillFront: ['#5e8577', '#355c54'], accent: '#e5a852'
    },
    10: {
      zh: ['一弯新月', '月上山头', '银光入水', '照亮归途', '云开月明', '只差一点', '月满人间'],
      en: ['A slender crescent', 'Rising above the ridge', 'Silver light on water', 'Lighting the road home', 'Clouds part gently', 'Almost whole', 'Full moon over the valley'],
      skyLight: ['#cfdbe6', '#ede6d8'], skyDark: ['#162133', '#233147'],
      hillBack: ['#6a7d91', '#26364d'], hillFront: ['#44586c', '#1c2b3d'], accent: '#f4df9e'
    }
  };

  let activeStoryId = 12;
  let theatreProgress = 0.5;
  let theatrePlaying = false;
  let theatreRAF = null;

  const theatreCanvas = document.getElementById('theatreCanvas');
  const theatreCtx = theatreCanvas.getContext('2d');
  const theatreScrubber = document.getElementById('theatreScrubber');
  const theatreDaysEl = document.getElementById('theatreDays');
  const theatreActBadge = document.getElementById('theatreActBadge');
  const theatreCaption = document.getElementById('theatreCaption');
  const btnPlayTheatre = document.getElementById('btnPlayTheatre');

  function drawTheatreCanvas() {
    const ctx = theatreCtx;
    const W = theatreCanvas.width;
    const H = theatreCanvas.height;
    const st = STORIES[activeStoryId];
    const dark = document.documentElement.dataset.theme === 'dark';
    const sky = dark ? st.skyDark : st.skyLight;
    const p = theatreProgress;

    const grad = ctx.createLinearGradient(0, 0, 0, H);
    grad.addColorStop(0, sky[0]);
    grad.addColorStop(1, sky[1]);
    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, W, H);

    // Sun or Moon arc
    const cx = 110 + p * 460;
    const cy = 115 - Math.sin(p * Math.PI) * 58;
    const halo = ctx.createRadialGradient(cx, cy, 6, cx, cy, 86);
    halo.addColorStop(0, activeStoryId === 10 ? 'rgba(248,236,192,0.55)' : 'rgba(244,185,112,0.45)');
    halo.addColorStop(1, 'rgba(248,236,192,0)');
    ctx.fillStyle = halo;
    ctx.beginPath(); ctx.arc(cx, cy, 86, 0, Math.PI * 2); ctx.fill();

    ctx.fillStyle = activeStoryId === 10 ? '#fbf2cf' : st.accent;
    ctx.beginPath(); ctx.arc(cx, cy, 22, 0, Math.PI * 2); ctx.fill();
    if (activeStoryId === 10 && p < 0.95) {
      ctx.fillStyle = sky[0];
      ctx.beginPath(); ctx.arc(cx + 8 + p * 34, cy - 3, 21, 0, Math.PI * 2); ctx.fill();
    }

    // Back ridge
    ctx.fillStyle = st.hillBack[dark ? 1 : 0];
    ctx.beginPath();
    ctx.moveTo(0, H);
    ctx.lineTo(0, 220);
    ctx.quadraticCurveTo(160, 140, 340, 210);
    ctx.quadraticCurveTo(510, 270, W, 175);
    ctx.lineTo(W, H);
    ctx.closePath();
    ctx.fill();

    // Foreground ridge / river
    ctx.fillStyle = st.hillFront[dark ? 1 : 0];
    ctx.beginPath();
    ctx.moveTo(0, H);
    ctx.lineTo(0, 268);
    ctx.quadraticCurveTo(220, 232, 430, 276);
    ctx.quadraticCurveTo(570, 304, W, 255);
    ctx.lineTo(W, H);
    ctx.closePath();
    ctx.fill();

    // Cabin / Lighthouse destination on right
    const houseX = 566;
    const houseY = 236;
    ctx.fillStyle = dark ? '#1a242b' : '#4a5a63';
    ctx.fillRect(houseX, houseY, 34, 28);
    ctx.beginPath();
    ctx.moveTo(houseX - 6, houseY);
    ctx.lineTo(houseX + 17, houseY - 18);
    ctx.lineTo(houseX + 40, houseY);
    ctx.closePath();
    ctx.fill();
    if (p > 0.62) {
      const glowAlpha = Math.min(1, (p - 0.62) * 3);
      ctx.fillStyle = `rgba(255, 214, 128, ${glowAlpha.toFixed(2)})`;
      ctx.fillRect(houseX + 12, houseY + 9, 10, 10);
    }

    // Protagonist moving smoothly across the 7 acts
    const px = 76 + p * 455;
    const py = 276 + Math.sin(p * Math.PI * 3) * 6;
    if (activeStoryId === 3) {
      // Paper boat
      ctx.fillStyle = '#fbf9f2';
      ctx.beginPath();
      ctx.moveTo(px - 18, py);
      ctx.lineTo(px + 18, py);
      ctx.lineTo(px + 10, py + 10);
      ctx.lineTo(px - 10, py + 10);
      ctx.closePath();
      ctx.fill();
      ctx.beginPath();
      ctx.moveTo(px, py - 18);
      ctx.lineTo(px + 12, py - 1);
      ctx.lineTo(px - 10, py - 1);
      ctx.closePath();
      ctx.fill();
    } else if (activeStoryId === 12) {
      // Snow fox silhouette + pawprints
      ctx.fillStyle = dark ? 'rgba(255,255,255,0.28)' : 'rgba(60,82,96,0.22)';
      for (let i = 0; i < Math.floor(p * 12); i++) {
        ctx.beginPath();
        ctx.arc(76 + i * 38, 286 + (i % 2) * 4, 2.5, 0, Math.PI * 2);
        ctx.fill();
      }
      ctx.fillStyle = '#e07a47';
      ctx.beginPath();
      ctx.ellipse(px, py, 14, 7.5, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.beginPath();
      ctx.arc(px + 12, py - 5, 6, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = '#faf8f2';
      ctx.beginPath();
      ctx.ellipse(px - 16, py - 2, 8, 4, -0.3, 0, Math.PI * 2);
      ctx.fill();
    } else {
      // Moon ripples on water
      ctx.strokeStyle = 'rgba(250, 238, 196, 0.55)';
      ctx.lineWidth = 2;
      for (let i = 0; i < 4; i++) {
        const w = 36 - i * 7;
        ctx.beginPath();
        ctx.moveTo(cx - w, 304 + i * 11);
        ctx.lineTo(cx + w, 304 + i * 11);
        ctx.stroke();
      }
    }
  }

  function renderTheatreUI() {
    const st = STORIES[activeStoryId];
    const idx = Math.min(6, Math.round(theatreProgress * 6));
    theatreActBadge.textContent = currentLang === 'zh' ? `第 ${idx + 1} / 7 幕` : `Act ${idx + 1} / 7`;
    theatreCaption.textContent = (currentLang === 'zh' ? st.zh : st.en)[idx];
    const labels = currentLang === 'zh' ? ['周一', '周二', '周三', '周四', '周五', '周六', '周日'] : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    theatreDaysEl.innerHTML = labels.map((lb, i) => `<button type="button" class="theatre-day-btn ${i === idx ? 'active' : ''}" data-act="${i}">${lb}</button>`).join('');
    btnPlayTheatre.querySelector('span').textContent = theatrePlaying ? t('theatre.pause') : t('theatre.play');
    drawTheatreCanvas();
  }

  theatreScrubber.addEventListener('input', () => {
    theatrePlaying = false;
    cancelAnimationFrame(theatreRAF);
    theatreProgress = Number(theatreScrubber.value) / 100;
    renderTheatreUI();
  });

  theatreDaysEl.addEventListener('click', (e) => {
    const btn = e.target.closest('[data-act]');
    if (!btn) return;
    theatrePlaying = false;
    cancelAnimationFrame(theatreRAF);
    theatreProgress = Number(btn.dataset.act) / 6;
    theatreScrubber.value = Math.round(theatreProgress * 100);
    renderTheatreUI();
  });

  document.getElementById('storyTabs').addEventListener('click', (e) => {
    const btn = e.target.closest('[data-story]');
    if (!btn) return;
    activeStoryId = Number(btn.dataset.story);
    document.querySelectorAll('#storyTabs .tab-pill').forEach((b) => b.classList.toggle('active', b === btn));
    renderTheatreUI();
  });

  btnPlayTheatre.addEventListener('click', () => {
    if (theatrePlaying) {
      theatrePlaying = false;
      cancelAnimationFrame(theatreRAF);
      renderTheatreUI();
      return;
    }
    theatrePlaying = true;
    if (theatreProgress >= 0.98) theatreProgress = 0;
    let last = performance.now();
    renderTheatreUI();
    function tick(now) {
      if (!theatrePlaying) return;
      const dt = (now - last) / 1000;
      last = now;
      theatreProgress += dt / 5.5;
      if (theatreProgress >= 1) {
        theatreProgress = 1;
        theatrePlaying = false;
      }
      theatreScrubber.value = Math.round(theatreProgress * 100);
      renderTheatreUI();
      if (theatrePlaying) theatreRAF = requestAnimationFrame(tick);
    }
    theatreRAF = requestAnimationFrame(tick);
  });

  /* ========================================================================
     5. INTERACTIVE SEASONAL WOODBLOCK PRINTS (岁时印谱)
     ======================================================================== */
  const SEASONS = {
    winter: {
      termsZh: ['立冬', '小雪', '大雪', '冬至', '小寒', '大寒'],
      termsEn: ['Lidong', 'Xiaoxue', 'Daxue', 'Dongzhi', 'Xiaohan', 'Dahan'],
      sky: '#dbe5ec', skyDark: '#1c2933', m1: '#698596', m2: '#3c5768', flora: '#24473a', accent: '#c9563c'
    },
    spring: {
      termsZh: ['立春', '雨水', '惊蛰', '春分', '清明', '谷雨'],
      termsEn: ['Lichun', 'Yushui', 'Jingzhe', 'Chunfen', 'Qingming', 'Guyu'],
      sky: '#ebe7d8', skyDark: '#232e27', m1: '#8ca692', m2: '#557960', flora: '#d4827d', accent: '#b84b39'
    },
    summer: {
      termsZh: ['立夏', '小满', '芒种', '夏至', '小暑', '大暑'],
      termsEn: ['Lixia', 'Xiaoman', 'Mangzhong', 'Xiazhi', 'Xiaoshu', 'Dashu'],
      sky: '#d9ebe4', skyDark: '#192d29', m1: '#598d7b', m2: '#2d6153', flora: '#e2a753', accent: '#b84b39'
    },
    autumn: {
      termsZh: ['立秋', '处暑', '白露', '秋分', '寒露', '霜降'],
      termsEn: ['Liqiu', 'Chushu', 'Bailu', 'Qiufen', 'Hanlu', 'Shuangjiang'],
      sky: '#efe2ce', skyDark: '#2b241d', m1: '#b88c5c', m2: '#7a5435', flora: '#c25236', accent: '#a63e2c'
    }
  };

  let activeSeason = 'winter';
  const stampedCounts = { winter: 3, spring: 2, summer: 1, autumn: 4 };
  const printCanvas = document.getElementById('printCanvas');
  const printCtx = printCanvas.getContext('2d');
  const printTermsEl = document.getElementById('printTerms');
  const stampFlash = document.getElementById('stampFlash');
  const wallpaperBadge = document.getElementById('wallpaperBadge');
  const printProgressNote = document.getElementById('printProgressNote');
  const stampBtnText = document.getElementById('stampBtnText');

  function drawPrintCanvas() {
    const ctx = printCtx;
    const W = printCanvas.width;
    const H = printCanvas.height;
    const s = SEASONS[activeSeason];
    const count = stampedCounts[activeSeason];
    const dark = document.documentElement.dataset.theme === 'dark';

    // Base rice paper
    ctx.fillStyle = dark ? '#202824' : '#f7f4ec';
    ctx.fillRect(0, 0, W, H);

    // Inner woodblock mat border
    ctx.strokeStyle = dark ? 'rgba(235,235,220,0.16)' : 'rgba(50,60,55,0.16)';
    ctx.lineWidth = 2;
    ctx.strokeRect(20, 20, W - 40, H - 40);

    // Layer 1: Sky wash
    if (count >= 1) {
      const g = ctx.createLinearGradient(0, 24, 0, H - 24);
      g.addColorStop(0, dark ? s.skyDark : s.sky);
      g.addColorStop(1, dark ? '#202824' : '#f7f4ec');
      ctx.fillStyle = g;
      ctx.fillRect(24, 24, W - 48, H - 48);
    }

    // Layer 2: Distant mountain silhouette
    if (count >= 2) {
      ctx.fillStyle = s.m1;
      ctx.globalAlpha = 0.72;
      ctx.beginPath();
      ctx.moveTo(24, H - 24);
      ctx.lineTo(24, 260);
      ctx.quadraticCurveTo(180, 145, 340, 225);
      ctx.quadraticCurveTo(490, 285, W - 24, 175);
      ctx.lineTo(W - 24, H - 24);
      ctx.closePath();
      ctx.fill();
      ctx.globalAlpha = 1;
    }

    // Layer 3: Foreground peak + mist band
    if (count >= 3) {
      ctx.fillStyle = s.m2;
      ctx.beginPath();
      ctx.moveTo(24, H - 24);
      ctx.lineTo(24, 315);
      ctx.quadraticCurveTo(190, 250, 390, 325);
      ctx.quadraticCurveTo(520, 355, W - 24, 280);
      ctx.lineTo(W - 24, H - 24);
      ctx.closePath();
      ctx.fill();
    }

    // Layer 4: Sun / Moon orb
    if (count >= 4) {
      ctx.fillStyle = activeSeason === 'winter' ? '#f5ecd4' : '#e6a55c';
      ctx.beginPath();
      ctx.arc(470, 118, 34, 0, Math.PI * 2);
      ctx.fill();
    }

    // Layer 5: Seasonal flora / pines / blossoms
    if (count >= 5) {
      ctx.fillStyle = s.flora;
      for (let i = 0; i < 6; i++) {
        const tx = 70 + i * 38;
        const th = 56 + (i % 3) * 18;
        ctx.beginPath();
        ctx.moveTo(tx, 345);
        ctx.lineTo(tx + 14, 345 - th);
        ctx.lineTo(tx + 28, 345);
        ctx.closePath();
        ctx.fill();
      }
    }

    // Layer 6: Vermilion collector seal + flying birds
    if (count >= 6) {
      ctx.strokeStyle = dark ? '#eae6d8' : '#2c3a35';
      ctx.lineWidth = 2;
      [[240, 128], [268, 114], [296, 132]].forEach(([bx, by]) => {
        ctx.beginPath();
        ctx.moveTo(bx - 10, by + 3);
        ctx.quadraticCurveTo(bx - 4, by - 5, bx, by);
        ctx.quadraticCurveTo(bx + 4, by - 5, bx + 10, by + 3);
        ctx.stroke();
      });

      // Vermilion seal stamp
      ctx.fillStyle = s.accent;
      ctx.fillRect(W - 88, 56, 36, 36);
      ctx.fillStyle = '#fbf7ee';
      ctx.font = '700 18px "Songti SC", serif';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillText('知时', W - 70, 75);
    }
  }

  function renderPrintTerms() {
    const s = SEASONS[activeSeason];
    const count = stampedCounts[activeSeason];
    const terms = currentLang === 'zh' ? s.termsZh : s.termsEn;
    printTermsEl.innerHTML = terms.map((label, i) => `
      <div class="term-chip ${i < count ? 'stamped' : ''}">${label}</div>
    `).join('');
    wallpaperBadge.hidden = count < 6;
    stampBtnText.textContent = count >= 6 ? t('prints.complete') : t('prints.stamp');
    printProgressNote.textContent = currentLang === 'zh'
      ? `本季已盖印 ${count} / 6 枚${count >= 6 ? '，画卷已成！' : '，再印 ' + (6 - count) + ' 枚解锁 4K 壁纸。'}`
      : `${count} / 6 seals stamped${count >= 6 ? ' — complete!' : ` (${6 - count} more to unlock 4K wallpaper).`}`;
    drawPrintCanvas();
  }

  document.getElementById('seasonTabs').addEventListener('click', (e) => {
    const btn = e.target.closest('[data-season]');
    if (!btn) return;
    activeSeason = btn.dataset.season;
    document.querySelectorAll('#seasonTabs .tab-pill').forEach((b) => b.classList.toggle('active', b === btn));
    renderPrintTerms();
  });

  document.getElementById('btnStampSeal').addEventListener('click', () => {
    if (stampedCounts[activeSeason] >= 6) return;
    stampedCounts[activeSeason] += 1;
    stampFlash.classList.remove('boom');
    void stampFlash.offsetWidth;
    stampFlash.classList.add('boom');
    renderPrintTerms();
  });

  document.getElementById('btnResetPrint').addEventListener('click', () => {
    stampedCounts[activeSeason] = 0;
    renderPrintTerms();
  });

  /* ========================================================================
     6. ATMOSPHERIC WEATHER LAB
     ======================================================================== */
  const WEATHER_PRESETS = {
    clear: {
      temp: '0°', condZh: '晴', condEn: 'Clear', feelZh: '体感严寒', feelEn: 'Feels frigid', emblem: '☀️',
      low: '-3°', high: '2°', dot: '60%',
      metrics: [
        { kZh: '体感温度', kEn: 'Feels Like', v: '-6°C', cZh: '严寒', cEn: 'Frigid' },
        { kZh: '相对湿度', kEn: 'Humidity', v: '38%', cZh: '偏干', cEn: 'Dry' },
        { kZh: '风速', kEn: 'Wind', v: '14 km/h', cZh: '微风', cEn: 'Breeze' },
        { kZh: '降水概率', kEn: 'Precip', v: '0%', cZh: '无雨', cEn: 'None' }
      ]
    },
    rain: {
      temp: '11°', condZh: '小雨', condEn: 'Light Rain', feelZh: '体感微凉', feelEn: 'Feels cool', emblem: '🌧️',
      low: '8°', high: '13°', dot: '64%',
      metrics: [
        { kZh: '体感温度', kEn: 'Feels Like', v: '9°C', cZh: '微凉', cEn: 'Cool' },
        { kZh: '相对湿度', kEn: 'Humidity', v: '84%', cZh: '潮湿', cEn: 'Humid' },
        { kZh: '风速', kEn: 'Wind', v: '18 km/h', cZh: '和风', cEn: 'Moderate' },
        { kZh: '降水概率', kEn: 'Precip', v: '75%', cZh: '较大概率', cEn: 'Likely' }
      ]
    },
    snow: {
      temp: '-2°', condZh: '小雪', condEn: 'Light Snow', feelZh: '体感严寒', feelEn: 'Feels freezing', emblem: '❄️',
      low: '-6°', high: '0°', dot: '66%',
      metrics: [
        { kZh: '体感温度', kEn: 'Feels Like', v: '-8°C', cZh: '严寒', cEn: 'Freezing' },
        { kZh: '相对湿度', kEn: 'Humidity', v: '72%', cZh: '偏湿', cEn: 'Damp' },
        { kZh: '风速', kEn: 'Wind', v: '16 km/h', cZh: '微风', cEn: 'Breeze' },
        { kZh: '降水概率', kEn: 'Precip', v: '85%', cZh: '明显降水', cEn: 'High' }
      ]
    },
    cloud: {
      temp: '16°', condZh: '阴', condEn: 'Overcast', feelZh: '体感舒适', feelEn: 'Comfortable', emblem: '☁️',
      low: '12°', high: '18°', dot: '68%',
      metrics: [
        { kZh: '体感温度', kEn: 'Feels Like', v: '16°C', cZh: '舒适', cEn: 'Comfy' },
        { kZh: '相对湿度', kEn: 'Humidity', v: '56%', cZh: '适宜', cEn: 'Ideal' },
        { kZh: '风速', kEn: 'Wind', v: '9 km/h', cZh: '轻风', cEn: 'Light' },
        { kZh: '降水概率', kEn: 'Precip', v: '15%', cZh: '极低', cEn: 'Low' }
      ]
    }
  };

  let activeWx = 'clear';
  const wxPreview = document.getElementById('wxPreview');

  function renderWeatherLab() {
    const p = WEATHER_PRESETS[activeWx];
    const zh = currentLang === 'zh';
    wxPreview.dataset.condition = activeWx;
    document.getElementById('wxCity').textContent = zh ? '上海' : 'Shanghai';
    document.getElementById('wxRegion').textContent = zh ? '· 中国' : '· China';
    document.getElementById('wxTemp').textContent = p.temp;
    document.getElementById('wxCond').textContent = zh ? p.condZh : p.condEn;
    document.getElementById('wxFeel').textContent = zh ? p.feelZh : p.feelEn;
    document.getElementById('wxEmblem').textContent = p.emblem;
    document.getElementById('wxLow').textContent = (zh ? '低 ' : 'L ') + p.low;
    document.getElementById('wxHigh').textContent = (zh ? '高 ' : 'H ') + p.high;
    document.getElementById('wxDot').style.left = p.dot;

    document.getElementById('wxMetrics').innerHTML = p.metrics.map((m) => `
      <div class="wx-tile">
        <div class="wx-tile-top">
          <span>${zh ? m.kZh : m.kEn}</span>
          <span class="wx-tile-cue">${zh ? m.cZh : m.cEn}</span>
        </div>
        <div class="wx-tile-val">${m.v}</div>
      </div>`).join('');

    const days = zh ? ['今天', '明天', '周三', '周四', '周五'] : ['Today', 'Tmrw', 'Wed', 'Thu', 'Fri'];
    const icons = [p.emblem, '⛅', '🌧️', '☁️', '❄️'];
    const ranges = ['-3°/2°', '-1°/6°', '3°/9°', '1°/7°', '-4°/1°'];
    document.getElementById('wxForecast').innerHTML = days.map((d, i) => `
      <div class="wx-fday ${i === 0 ? 'active' : ''}">
        <div>${d}</div>
        <div class="wx-fday-ic">${icons[i]}</div>
        <div class="wx-fday-t">${ranges[i]}</div>
      </div>`).join('');
  }

  document.getElementById('weatherModeTabs').addEventListener('click', (e) => {
    const btn = e.target.closest('[data-wx]');
    if (!btn) return;
    activeWx = btn.dataset.wx;
    document.querySelectorAll('#weatherModeTabs .mini-pill').forEach((b) => b.classList.toggle('active', b === btn));
    renderWeatherLab();
  });

  /* ========================================================================
     7. INTERACTIVE MACOS MENU BAR SIMULATOR (ALL 8 STYLES)
     ======================================================================== */
  const SVG_DYN_CAL = (day) => `
    <svg viewBox="0 0 18 18" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.35" stroke-linecap="round">
      <rect x="1.8" y="3.6" width="14.4" height="12.6" rx="2.6"></rect>
      <path d="M5.2 1.5v3.1M9 1.5v3.1M12.8 1.5v3.1"></path>
      <text x="9" y="13.2" text-anchor="middle" fill="currentColor" stroke="none" font-size="8.6" font-weight="700" font-family="-apple-system, sans-serif">${day}</text>
    </svg>`;

  const SVG_BRAND_CAL = `
    <svg viewBox="0 0 18 18" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.35" stroke-linecap="round">
      <rect x="1.8" y="3.6" width="14.4" height="12.6" rx="2.6"></rect>
      <path d="M5.2 1.5v3.1M9 1.5v3.1M12.8 1.5v3.1"></path>
      <circle cx="8.1" cy="9.9" r="2.2" fill="currentColor" stroke="none"></circle>
      <path d="M10.4 7.5a3.1 3.1 0 1 1-2.5 5.1 2.7 2.7 0 0 0 2.5-5.1Z" fill="currentColor" stroke="none"></path>
    </svg>`;

  const SVG_SUN = `
    <svg viewBox="0 0 18 18" width="15" height="15" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round">
      <circle cx="9" cy="9" r="3.2"></circle>
      <path d="M9 2v1.6M9 14.4V16M2 9h1.6M14.4 9H16M4 4l1.1 1.1M12.9 12.9L14 14M4 14l1.1-1.1M12.9 5.1L14 4"></path>
    </svg>`;

  const MB_STYLES = [
    { id: 'dyn', zh: '动态日历图标', en: 'Dynamic Icon', tagZh: '默认', tagEn: 'Default', html: () => SVG_DYN_CAL(todayDate.getDate()) },
    { id: 'brand', zh: '应用图标（知时）', en: 'Brand Emblem', tagZh: '日月徽标', tagEn: 'Eclipse', html: () => SVG_BRAND_CAL },
    { id: 'name', zh: '应用名称', en: 'App Name', tagZh: '知时', tagEn: '知时', html: () => '<span>知时</span>' },
    { id: 'day', zh: '仅当日数字', en: 'Day Number', tagZh: String(todayDate.getDate()), tagEn: String(todayDate.getDate()), html: () => `<span>${todayDate.getDate()}</span>` },
    { id: 'full', zh: '完整日期', en: 'Full Date', tagZh: '月日 + 星期', tagEn: 'Date + Day', html: () => `<span>${todayDate.getMonth() + 1}月${todayDate.getDate()}日 周${['日','一','二','三','四','五','六'][todayDate.getDay()]}</span>` },
    { id: 'lunar', zh: '农历 / 节气', en: 'Lunar / Term', tagZh: '知时特色', tagEn: 'Almanac', html: () => `<span>${getLunarInfo(todayDate).short}</span>` },
    { id: 'wx', zh: '当日天气', en: 'Live Weather', tagZh: '图标 + 温度', tagEn: 'Icon + Temp', html: () => `${SVG_SUN}<span>2°C</span>` },
    { id: 'combo', zh: '图标 + 天气', en: 'Icon + Weather', tagZh: '效率组合', tagEn: 'Combo', html: () => `${SVG_DYN_CAL(todayDate.getDate())}${SVG_SUN}<span>2°C</span>` }
  ];

  let activeMbStyle = 'dyn';
  const macosBarWrap = document.getElementById('macosBarWrap');
  const mbWallpaperToggle = document.getElementById('mbWallpaperToggle');

  function renderMenuBarLab() {
    const zh = currentLang === 'zh';
    const current = MB_STYLES.find((s) => s.id === activeMbStyle) || MB_STYLES[0];
    document.getElementById('kairosStatusPreview').innerHTML = current.html();
    document.getElementById('mbTooltipPreview').textContent = zh
      ? `悬停提示：${todayDate.getFullYear()}年${todayDate.getMonth() + 1}月${todayDate.getDate()}日 ${WEEKDAYS_ZH[todayDate.getDay()]} · ${getLunarInfo(todayDate).short} · 上海 2°C 晴`
      : `Tooltip: ${MONTHS_EN[todayDate.getMonth()]} ${todayDate.getDate()}, ${todayDate.getFullYear()} · ${getLunarInfo(todayDate).short} · Shanghai 2°C Clear`;
    const isDarkBar = macosBarWrap.dataset.barTheme === 'dark';
    mbWallpaperToggle.textContent = isDarkBar ? t('labs.mbToggleLight') : t('labs.mbToggle');

    document.getElementById('mbStyleGrid').innerHTML = MB_STYLES.map((s) => `
      <button type="button" class="mb-style-btn ${s.id === activeMbStyle ? 'active' : ''}" data-mb="${s.id}">
        <span>${zh ? s.zh : s.en}</span>
        <span class="mb-style-tag">${zh ? s.tagZh : s.tagEn}</span>
      </button>`).join('');
  }

  document.getElementById('mbStyleGrid').addEventListener('click', (e) => {
    const btn = e.target.closest('[data-mb]');
    if (!btn) return;
    activeMbStyle = btn.dataset.mb;
    renderMenuBarLab();
  });

  mbWallpaperToggle.addEventListener('click', () => {
    macosBarWrap.dataset.barTheme = macosBarWrap.dataset.barTheme === 'dark' ? 'light' : 'dark';
    renderMenuBarLab();
  });

  /* ========================================================================
     8. LOCAL LETTERS ENVELOPE, COPY COMMAND & SCROLL REVEAL
     ======================================================================== */
  const envelopeVisual = document.getElementById('envelopeVisual');
  const envHint = document.getElementById('envHint');

  function updateEnvelopeHint() {
    envHint.textContent = envelopeVisual.classList.contains('opened') ? t('mail.hintOpened') : t('mail.hint');
  }

  function toggleEnvelope() {
    envelopeVisual.classList.toggle('opened');
    updateEnvelopeHint();
  }
  envelopeVisual.addEventListener('click', toggleEnvelope);
  envelopeVisual.addEventListener('keydown', (e) => {
    if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); toggleEnvelope(); }
  });

  const btnCopyCmd = document.getElementById('btnCopyCmd');
  if (btnCopyCmd) {
    btnCopyCmd.addEventListener('click', async () => {
      const cmdEl = document.getElementById('quarantineCmd');
      if (!cmdEl) return;
      try {
        await navigator.clipboard.writeText(cmdEl.textContent);
        btnCopyCmd.textContent = t('dl.copied');
        setTimeout(() => { btnCopyCmd.textContent = t('dl.copy'); }, 2000);
      } catch (_) {}
    });
  }

  document.documentElement.classList.add('js-reveal');
  const observer = new IntersectionObserver((entries) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting) {
        entry.target.classList.add('visible');
        observer.unobserve(entry.target);
      }
    });
  }, { threshold: 0.08 });
  document.querySelectorAll('.reveal').forEach((el) => observer.observe(el));

  // Initial render
  syncPaperSwatches();
  applyI18n();
})();

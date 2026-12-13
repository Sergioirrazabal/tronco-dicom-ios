/* TRONCO DICOM · adaptación del visor web a la app nativa de iPhone/iPad.
 * Se carga antes del script principal del visor. Fuera de la app (navegador, PWA) no hace nada. */
(function () {
  'use strict';
  var C = window.Capacitor;
  if (!C || !C.isNativePlatform || !C.isNativePlatform()) return;
  var P = C.Plugins, T = P.TroncoNative, FS = P.Filesystem, SH = P.Share;
  document.documentElement.classList.add('ios-app');

  /* ---------- Archivos: el iPhone no "descarga"; se guardan y se ofrece el menú Compartir ---------- */
  function blobToBase64(blob) {
    return new Promise(function (res, rej) {
      var r = new FileReader();
      r.onload = function () { var s = String(r.result); res(s.slice(s.indexOf(',') + 1)); };
      r.onerror = function () { rej(r.error); };
      r.readAsDataURL(blob);
    });
  }
  /** Escribe el archivo en la caché de la app por partes (los estudios pueden pesar cientos de MB). */
  async function saveToCache(blob, name) {
    var safe = String(name || 'archivo').replace(/[\\/:*?"<>|]+/g, '_').slice(0, 120) || 'archivo';
    var path = 'compartir/' + Date.now() + '-' + Math.random().toString(36).slice(2, 7) + '/' + safe;
    var CH = 3 * 1024 * 1024;
    var total = Math.max(blob.size, 1);
    for (var i = 0; i < total; i += CH) {
      var data = await blobToBase64(blob.slice(i, i + CH));
      if (i === 0) await FS.writeFile({ path: path, data: data, directory: 'CACHE', recursive: true });
      else await FS.appendFile({ path: path, data: data, directory: 'CACHE' });
    }
    return (await FS.getUri({ path: path, directory: 'CACHE' })).uri;
  }
  async function cleanCache() {
    try { await FS.rmdir({ path: 'compartir', directory: 'CACHE', recursive: true }); } catch (e) { /* no había nada */ }
  }
  function isCancel(e) { return /cancel/i.test((e && (e.message || e.errorMessage)) || ''); }

  async function share(d) {
    d = d || {};
    var files;
    if (d.files && d.files.length) {
      files = [];
      for (var i = 0; i < d.files.length; i++) files.push(await saveToCache(d.files[i], d.files[i].name));
    }
    try {
      await SH.share({ title: d.title, text: d.text, url: d.url, files: files, dialogTitle: d.title || 'Compartir' });
    } catch (e) {
      if (isCancel(e)) throw new DOMException('Cancelado', 'AbortError');
      throw e;
    }
  }
  try {
    Object.defineProperty(navigator, 'share', { value: share, configurable: true, writable: true });
    Object.defineProperty(navigator, 'canShare', { value: function () { return true; }, configurable: true, writable: true });
  } catch (e) { /* navegador sin soporte para redefinir */ }

  // Lo que el visor "descarga" (captura PNG, estudio ZIP, PDF, QR…) abre el menú Compartir:
  // ahí se puede «Guardar en Archivos», «Guardar imagen» o enviarlo por WhatsApp o correo.
  var pending = Promise.resolve();
  async function download(href, name) {
    var blob = await (await fetch(href)).blob();
    var uri = await saveToCache(blob, name);
    try { await SH.share({ files: [uri], dialogTitle: name }); } catch (e) { /* cancelado */ }
  }
  function queueDownload(href, name) {
    pending = pending.then(function () { return download(href, name); }).catch(function (e) {
      alert('No se pudo guardar el archivo: ' + ((e && e.message) || e));
    });
    return pending;
  }
  var origClick = HTMLAnchorElement.prototype.click;
  HTMLAnchorElement.prototype.click = function () {
    if (this.hasAttribute('download') && this.href) { queueDownload(this.href, this.download || 'archivo'); return; }
    return origClick.call(this);
  };
  document.addEventListener('click', function (e) {
    var a = e.target && e.target.closest && e.target.closest('a[download]');
    if (a && a.href) { e.preventDefault(); queueDownload(a.href, a.download || 'archivo'); }
  }, true);

  /* ---------- WhatsApp, correo, Gmail y sitios externos: se abren en su app ---------- */
  function openExternal(url) {
    var abs = new URL(url, location.href).href;
    // Si antes se preparó un archivo, primero se termina el menú Compartir.
    pending.then(function () {
      return T.openExternal({ url: abs });
    }).catch(function (e) { alert((e && e.message) || 'No se pudo abrir: ' + abs); });
  }
  window.open = function (url) {
    if (url) openExternal(url);
    var fake = { closed: false, close: function () {}, focus: function () {} };
    Object.defineProperty(fake, 'opener', { get: function () { return null; }, set: function () {} });
    return fake;
  };

  /* ---------- Imprimir con AirPrint ---------- */
  window.print = function () {
    window.dispatchEvent(new Event('beforeprint'));
    T.print({ name: document.title || 'TRONCO DICOM' })
      .catch(function (e) { alert('No se pudo imprimir: ' + ((e && e.message) || e)); })
      .then(function () { window.dispatchEvent(new Event('afterprint')); });
  };
  // Páginas que se imprimen solas dentro de un iframe (por ejemplo, el código QR)
  var srcdoc = Object.getOwnPropertyDescriptor(HTMLIFrameElement.prototype, 'srcdoc');
  if (srcdoc && srcdoc.set) {
    Object.defineProperty(HTMLIFrameElement.prototype, 'srcdoc', {
      configurable: true,
      get: function () { return srcdoc.get.call(this); },
      set: function (v) {
        if (typeof v === 'string' && /print\(\)/.test(v)) {
          T.printHtml({ html: v.replace(/\sonload="[^"]*print\(\)[^"]*"/g, '') })
            .catch(function (e) { alert('No se pudo imprimir: ' + ((e && e.message) || e)); });
          v = '<!DOCTYPE html><html><body></body></html>';
        }
        srcdoc.set.call(this, v);
      }
    });
  }

  /* ---------- Estudios abiertos desde Archivos, WhatsApp, Mail, AirDrop… ---------- */
  var queue = [], busy = false;
  async function openReceived(items) {
    queue.push.apply(queue, items || []);
    if (busy) return;
    busy = true;
    try {
      while (queue.length) {
        var batch = queue.splice(0), files = [];
        for (var i = 0; i < batch.length; i++) {
          var r = await fetch(C.convertFileSrc(batch[i].url));
          var b = await r.blob();
          files.push(new File([b], batch[i].name, { type: b.type || 'application/octet-stream' }));
        }
        while (typeof window.loadFiles !== 'function') await new Promise(function (r) { setTimeout(r, 100); });
        await window.loadFiles(files, { replace: true });
      }
    } catch (e) {
      alert('No se pudo abrir el archivo recibido: ' + ((e && e.message) || e));
    } finally { busy = false; }
  }

  /* ---------- Configuración: bloqueo con Face ID / Touch ID / código ---------- */
  function biometryLabel(b) {
    return b === 'faceID' ? 'Face ID' : b === 'touchID' ? 'Touch ID' : 'el código del equipo';
  }
  async function addLockSetting() {
    var anchor = document.querySelector('#cfgDlg section[data-sec="logo"]') || document.querySelector('#cfgDlg section');
    if (!anchor || document.getElementById('iosLock')) return;
    var st = await T.getLock();
    var wrap = document.createElement('div');
    wrap.innerHTML =
      '<div class="sheet-t" style="margin-top:14px">Seguridad en este iPhone/iPad</div>' +
      '<label class="chk"><input type="checkbox" id="iosLock"> Pedir ' + biometryLabel(st.biometry) +
      ' al abrir TRONCO DICOM</label>' +
      '<p class="note">Protege los estudios de los pacientes: al volver a la app se pide desbloquear, y en el selector de apps ' +
      'no se ven las imágenes.</p><p id="iosLockMsg" class="note"></p>';
    anchor.appendChild(wrap);
    var cb = wrap.querySelector('#iosLock'), msg = wrap.querySelector('#iosLockMsg');
    cb.checked = !!st.enabled;
    if (st.biometry === 'none') { cb.disabled = true; msg.textContent = 'Configura un código en Ajustes → Face ID y código para poder usarlo.'; }
    cb.onchange = async function () {
      var want = cb.checked;
      try {
        var r = await T.setLock({ enabled: want });
        cb.checked = r.enabled;
        msg.textContent = r.enabled ? 'Bloqueo activado.' : 'Bloqueo desactivado.';
      } catch (e) {
        cb.checked = !want;
        msg.textContent = (e && e.message) || 'No se pudo cambiar el bloqueo.';
      }
    };
  }

  /** En la app no tiene sentido «Abrir carpeta» ni publicar la app web para iPhone. */
  function hideWebOnly() {
    var ca = document.getElementById('cfgApp'), row = ca && ca.closest('.row');
    if (row) {
      [row.previousElementSibling, row, row.nextElementSibling, document.getElementById('cfgAppMsg')].forEach(function (el) {
        if (el && (el === row || el.id === 'cfgAppMsg' || el.classList.contains('sheet-t') || el.classList.contains('note'))) el.style.display = 'none';
      });
    }
    var css = document.createElement('style');
    css.textContent = '#btnFolder,[data-proxy=btnFolder],#lApp{display:none!important}';
    document.head.appendChild(css);
  }

  function start() {
    cleanCache();
    hideWebOnly();
    addLockSetting().catch(function () {});
    T.addListener('fileOpened', function (f) { openReceived([f]); });
    T.ready().then(function (r) { if (r && r.files && r.files.length) openReceived(r.files); });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
  else start();

  // Para los pocos lugares del visor que lo necesitan (por ejemplo, mailto:)
  window.TRONCO_IOS = { openExternal: openExternal, share: share };
})();

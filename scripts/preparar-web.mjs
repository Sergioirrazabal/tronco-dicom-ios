// Prepara el visor para la app: copia tronco-dicom.html a www/index.html y le agrega la adaptación a iOS.
// Uso: node scripts/preparar-web.mjs [ruta/a/tronco-dicom.html]
import { readFileSync, writeFileSync, mkdirSync, copyFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const src = process.argv[2] || join(root, 'web', 'tronco-dicom.html');
let html = readFileSync(src, 'utf8');

function replaceOnce(from, to, what) {
  const n = html.split(from).length - 1;
  if (n !== 1) throw new Error(`No se encontró exactamente una vez: ${what} (${n} veces). ¿Cambió el visor?`);
  html = html.replace(from, to);
}

// 1. La adaptación a iOS se carga antes que todo el visor
replaceOnce('<script id="tronco-brand-init">', '<script src="tronco-ios.js"></script>\n<script id="tronco-brand-init">', 'script inicial del visor');
// 2. El correo (mailto:) se abre con la app Mail en vez de navegar fuera del visor
replaceOnce('  location.href = url;\n', '  if (window.TRONCO_IOS) window.TRONCO_IOS.openExternal(url); else location.href = url;\n', 'apertura del correo');

mkdirSync(join(root, 'www'), { recursive: true });
writeFileSync(join(root, 'www', 'index.html'), html);
copyFileSync(join(root, 'web', 'tronco-ios.js'), join(root, 'www', 'tronco-ios.js'));
const ver = (html.match(/TRONCO DICOM (\d+(?:\.\d+)+)/) || [])[1];
console.log('Visor listo en www/index.html' + (ver ? ' (versión ' + ver + ')' : ''));

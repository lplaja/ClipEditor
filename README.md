# ClipEditor

Historial del portapapeles editable para la barra de menú de macOS, con un editor de fórmulas LaTeX y un bloc de notas.

## Qué hace

**Historial**
- Guarda las últimas 59 copias (texto con formato e imágenes), sin duplicados.
- Cada copia se puede copiar de nuevo o pegar directamente en la aplicación anterior (botones Copiar y Pegar). Un clic solo la despliega.
- Editor de texto con formato y deshacer/rehacer, con transformaciones de un clic: unir líneas, mayúsculas, minúsculas, tipo título, quitar formato, limpiar espacios y quitar líneas vacías.
- Editor de imágenes: girar, voltear, recortar, cambiar de tamaño y extraer el texto (OCR).
- Fijar copias para que no se borren.

**Fórmulas**
- Editor LaTeX con vista previa en directo (KaTeX, sin conexión a internet).
- Entornos equation, align, gather, cases, array, matrices y similares. `tabular` y `eqnarray` se convierten solos a `array`.
- Lista de fórmulas con miniatura, búsqueda y fijado.
- Copiar como LaTeX, imagen (PNG) o MathML.

**Notas**
- Varias notas con texto enriquecido, lista, búsqueda y guardado automático.
- Fijar y copiar al portapapeles desde la lista.

**General**
- Todo se conserva al cerrar y reabrir la aplicación.
- Opción de abrir al iniciar sesión.
- No usa red, no hay cuentas ni telemetría.

## Requisitos

macOS 13 (Ventura) o posterior.

## Instalar

### Opción 1: descargar la aplicación

1. En la sección [Releases](../../releases) descarga `ClipEditor-universal.zip` (sirve para Mac con Apple Silicon e Intel).
2. Descomprime y arrastra `ClipEditor.app` a la carpeta Aplicaciones.
3. La aplicación no está notarizada por Apple, así que macOS la bloqueará la primera vez. Para abrirla: Ajustes del Sistema, Privacidad y seguridad, y pulsa "Abrir igualmente" junto al aviso de ClipEditor. Como alternativa, en Terminal:

       xattr -dr com.apple.quarantine /Applications/ClipEditor.app

### Opción 2: compilarla tú

Necesitas las herramientas de línea de comandos de Xcode (`xcode-select --install`). No hace falta abrir Xcode.

    git clone https://github.com/lplaja/ClipEditor.git
    cd ClipEditor
    ./build.sh

Crea `ClipEditor.app` y la abre. Con `./build.sh --universal` genera además `ClipEditor-universal.zip`.

## Permisos

- **Accesibilidad**: solo para el botón Pegar, que simula Cmd+V en la aplicación anterior. Si no lo concedes, el resto funciona igual.
- **Portapapeles**: si macOS pregunta si permites que ClipEditor lea el portapapeles de otras aplicaciones, elige "Permitir siempre".

## Privacidad

El historial se guarda en disco, sin cifrar, en `~/Library/Application Support/ClipEditor/`. Contiene lo que hayas copiado, así que ten esto en cuenta si copias información delicada. ClipEditor ignora lo que los gestores de contraseñas marcan como oculto o temporal. Puedes vaciar el historial con "Borrar no fijados" o borrando esa carpeta.

## Créditos

Hecho por lplaja con ayuda de Claude (vibe coded). Las fórmulas se dibujan con [KaTeX](https://katex.org) (licencia MIT, ver `THIRD_PARTY_NOTICES.md`).

## Apoyo

Si ClipEditor te resulta útil, puedes invitarme a un café. Es totalmente voluntario.

[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-ffdd00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=black)](https://buymeacoffee.com/lplaja)

## Licencia

[MIT](LICENSE)

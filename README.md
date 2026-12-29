# GordoLetras

Teleprompter para macOS sincronizado por SMPTE LTC. Prototipo técnico (B01–B06); ver `STATUS.md`,
`AGENTS.md` (relevo), `docs/LIBRARY.md`, `docs/INSTALL.md` y `docs/ARCHITECTURE.md`.

Incluye [libltc](ThirdParty/libltc/README.md) (LGPL-3.0-or-later).

En Biblioteca (⌘L), selecciona una canción para abrir Song Timeline y Lyrics Editor. Puedes ensayar sin
audio, ajustar por frames y guardar con ⌘S. Añade un Blank final al Song Timeline para delimitar la
canción en Auto. Selecciona los fps de la señal en el operador. El LTC identifica la canción y la frase
por su TC absoluto. Ante un solapamiento, elige una de las canciones indicadas.

En Lyrics Control, un clic o ← → cambian de frase y pasan a Manual. Puedes elegir también cualquier
canción guardada en Manual. Pulsa ⌘R con LTC activo para volver a Auto.
Consulta [edición y compatibilidad](docs/LIBRARY.md#edición-b05) antes de intercambiar archivos v2.

Consulta los [espacios de trabajo, el Editor de pantalla y el reloj del show](docs/DISPLAY.md).

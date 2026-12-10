# Авторство й ліцензії ресурсів

## Шрифти (SIL Open Font License 1.1, тексти ліцензій у `fonts/OFL-*.txt`)
- **Ruslan Display** — Oleg Snarsky, Denis Masharov, Vladimir Rabdu. Заголовки.
- **Old Standard TT** — Alexey Kryukov. Основний текст.
- **Kurale** — The Kurale Project Authors (Eduardo Tunni). Текст листів.
- **Marck Script** — Denis Masharov. Підписи від руки.
- **DejaVu Sans** (лише значки: стрілки, ●▲★✘ тощо, `fonts/DejaVuSans-Symbols.ttf`) — DejaVu fonts team, вільна ліцензія Bitstream Vera, текст у `fonts/LICENSE-dejavu.txt`. Запасний шрифт: у браузері системних шрифтів немає.

## Графіка
- Карта, папір, печатка, штрихування — намальовано кодом (`tools/art/`), власна робота проєкту.
- Межі полків на карті наближені: зібрані з клітинок навколо полкових і сотенних міст (реєстр 1649 та пізніші переліки).

## Портрети (ui/art/portraits/, обробка — tools/art/portraits.py: кадр, очищення растру, колоризація, світлотінь, позолочена рамка)
- Колоризація — нейромережа DDColor (Kang et al., 2023), Apache 2.0: https://github.com/piddnad/DDColor, ONNX-версія https://huggingface.co/ipsilondev/ddcolor-onnx. Перемальовування олійним портретом — Stable Diffusion img2img з моделлю DreamShaper 8 (https://huggingface.co/Lykon/dreamshaper-8, CreativeML OpenRAIL-M) і ControlNet lineart (https://huggingface.co/lllyasviel/control_v11p_sd15_lineart, OpenRAIL), що тримає контури гравюри. Моделі лише інструменти обробки, у гру не входять; обличчя й постави взято з гравюр. Кольори — правдоподібна реконструкція, не історичне джерело.
- Виговський, Юрій Хмельницький, Тетеря, Брюховецький, Дорошенко, Многогрішний, Самойлович, Богун — гравюри з книги Миколи Аркаса «Історія України-Русі» (1912). Суспільне надбання. Вікісховище, категорія «Portraits of Cossacks from History of Ukraine-Rusʹ (Arkas)».
- Яким Сомко — «Yakym Somko (Portrait print).jpg», Наукове товариство імені Шевченка, Вікісховище, CC BY 4.0.
- Іван Сірко — фрагмент етюду Іллі Рєпіна «Сірко» (1889), Вікісховище, суспільне надбання.

## Звук

Тимчасові звуки інтерфейсу (`audio/sfx/*.wav`) синтезовано з нуля скриптом
`tools/audio/gen_sfx.py` для цієї гри; суспільне надбання (CC0). Справжні записи
замінять їх пізніше, з джерелами й ліцензіями в цьому розділі.

Музика (`audio/music/*.ogg`): власні аранжування для цієї гри в дусі українського бароко
(партесний спів, кант, козацька пісня), написані нотами в `tools/audio/compose.py` і озвучені
звукобанком FluidR3_GM (ліцензія MIT, Frank Wen). Суспільне надбання (CC0). Тимчасові,
до живого запису.

Атмосфера (`audio/ambience/*.ogg`: зима, весна, літо, осінь, табір) синтезована з нуля
скриптом `tools/audio/gen_ambience.py`; суспільне надбання (CC0).

## Іконки й оформлення кнопок

Іконки показників (`ui/icons/*.svg`) і текстури кнопок (`ui/art/kit/*.png`,
`tools/art/ui_kit.py`) намальовано для цієї гри; CC0.

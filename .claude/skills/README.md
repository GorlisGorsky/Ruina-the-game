# Скіли для Claude Code

Ці скіли лежать у репозиторії, тож Claude Code підхоплює їх сам у кожній сесії з цим
проєктом (і в хмарі, і на вашому комп'ютері). Встановлювати нічого не треба.

| Скіл | Для чого | Звідки |
| --- | --- | --- |
| `godot-gdscript` | Типізований GDScript 2.0, перевірка компіляції всіх скриптів | awesome-gamedev-agent-skills |
| `godot-nodes-scenes` | Сцени, автозавантаження, перевірка зламаних `res://` шляхів | awesome-gamedev-agent-skills |
| `godot-signals-groups` | Сигнали й групи | awesome-gamedev-agent-skills |
| `godot-ui-control` | Інтерфейс із Control-вузлів, контейнери, теми | awesome-gamedev-agent-skills |
| `godot-gdscript-headless-testing` | Тести без вікна (`godot --headless`) | awesome-gamedev-agent-skills |
| `godot-export` | Експорт, зокрема під Android | awesome-gamedev-agent-skills |
| `game-ui-ux` | Правила інтерфейсу: масштабування, безпечні зони телефона | awesome-gamedev-agent-skills |
| `mobile-game-dev` | Мобільна специфіка: батарея, дотик, життєвий цикл застосунку | skills-for-antigravity |
| `godot-audio` | Звук у Godot: аудіошини, гучність, цикли, повзунки | awesome-gamedev-agent-skills |
| `audio-design` | Зведення, дакінг, адаптивна музика (без прив'язки до рушія) | awesome-gamedev-agent-skills |
| `godot-animation` | AnimationPlayer, Tween, переходи | awesome-gamedev-agent-skills |
| `godot-shaders` | Шейдери canvas_item: знебарвлення, «чорнило проступає», тонування сезонів | awesome-gamedev-agent-skills |
| `game-feel` | «Відгук» на дії: пружні Tween, трусіння, підсвітка | awesome-gamedev-agent-skills |

## Джерела й ліцензії

Обидва джерела під ліцензією Apache 2.0, тексти ліцензій лежать поруч.

- https://github.com/gamedev-skills/awesome-gamedev-agent-skills, коміт `523eb36`
  (каталог `skills/`); `godot-audio`, `audio-design`, `godot-animation`, `godot-shaders`, `game-feel` — коміт `38c4a02`. Файл `NOTICE-awesome-gamedev-agent-skills` — їхнє повідомлення.
- https://github.com/omer-metin/skills-for-antigravity, коміт `e8dcf4e`
  (`skills/mobile-game-dev`).

Скіли скопійовано без змін. Щоб оновити, скопіюйте свіжі теки з цих репозиторіїв.

Повний набір (усі рушії й жанри) можна поставити як плагін у локальний Claude Code:

```
claude plugin marketplace add gamedev-skills/awesome-gamedev-agent-skills
claude plugin install godot@awesome-gamedev-agent-skills
```

## Рецензенти (субагенти)

У `.claude/agents/` описано команду рецензентів. Claude Code викликає їх за назвою.

| Агент | Роль |
| --- | --- |
| `suchasnyi-heimer` | Сучасний мобільний геймер: перше враження, зручність, читабельність |
| `dyzainer` | Дизайнер UI та арту: візуальна система, розкладка, ТЗ на графіку |
| `zvukorezhyser` | Звукорежисер: музика, звуки, ліцензії, аудіо в Godot |
| `istoryk` | Історик доби Руїни: факти й анахронізми в тексті та зображеннях |
| `heimer-stratehiy` | Фанат EU4/CK3: глибина рішень і баланс |
| `filoloh` | Філолог: мова XVII ст., стиль за docs/STYLE_UK.md |

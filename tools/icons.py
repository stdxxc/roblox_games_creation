"""Значки интерфейса: python3 tools/icons.py [просмотр.png] (нужен node с playwright).
Рисует assets/ui/Icons.png — белые значки на прозрачном, 8×4 клетки по 128, цвет задаёт игра — и разметку src/shared/Icons.luau."""
import os, subprocess, sys, tempfile
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
F = 'fill="#fff" stroke="none"'
ICONS = {
    # кнопки
    "Run": f'<circle cx="41" cy="11" r="5.5" {F}/><path d="M36 21 L28 36 L39 43 L35 57 M28 36 L21 46 L8 46 M36 21 L24 20 L16 29 M36 21 L44 31 L54 29"/>',
    "Crouch": f'<circle cx="41" cy="21" r="5.5" {F}/><path d="M35 30 C24 29 16 35 15 45 L33 44 L29 57 L41 57 M34 32 L42 42 L52 40 M15 45 L13 57 L20 57"/>',
    "Light": '<path d="M7 27 H30 V37 H7 Z M30 27 L41 19 V45 L30 37 M49 32 H58 M48 21 L56 15 M48 43 L56 49 M16 27 V31"/>',
    "Throw": '<g transform="rotate(38 32 32)"><path d="M28 7 H36 V20 C36 25 43 27 43 35 V53 C43 56 41 57 39 57 H25 C23 57 21 56 21 53 V35 C21 27 28 25 28 20 Z M21 40 H43"/></g>',
    "Leave": '<path d="M32 9 H13 V55 H32 M26 32 H55 M45 22 L55 32 L45 42"/>',
    "Next": f'<path d="M5 32 C15 15 49 15 59 32 C49 49 15 49 5 32 Z"/><circle cx="32" cy="32" r="7" {F}/>',
    "Journal": '<path d="M32 17 C25 11 15 10 7 12 V50 C15 48 25 49 32 55 C39 49 49 48 57 50 V12 C49 10 39 11 32 17 Z M32 17 V55 M15 22 L24 24 M15 31 L24 33"/>',
    "Hand": '<path d="M24 36 V13 C24 7 33 7 33 13 V29 C33 24 41 24 41 29 V32 C41 27 49 28 49 33 V42 C49 52 43 58 35 58 H32 C26 58 23 55 20 50 L12 38 C9 33 15 29 19 33 L24 39"/>',
    # состояние
    "Heart": f'<path d="M32 55 C10 40 6 30 7 21 C9 9 25 7 32 19 C39 7 55 9 57 21 C58 30 54 40 32 55 Z" fill="#fff"/>',
    "HeartGone": '<path d="M32 55 C10 40 6 30 7 21 C9 9 25 7 32 19 C39 7 55 9 57 21 C58 30 54 40 32 55 Z M32 19 L26 29 L37 35 L31 45"/>',
    "People": f'<circle cx="23" cy="21" r="8" {F}/><circle cx="44" cy="24" r="6.5" {F}/><path d="M7 53 C7 34 39 34 39 53 Z" {F}/><path d="M43 53 H58 C58 39 49 34 41 36 C44 40 45 46 43 53 Z" {F}/>',
    "Flash": f'<circle cx="32" cy="32" r="7" {F}/><path d="M32 6 V17 M32 47 V58 M6 32 H17 M47 32 H58 M14 14 L21 21 M43 43 L50 50 M50 14 L43 21 M21 43 L14 50"/>',
    "Bottle": '<path d="M28 6 H36 V19 C36 25 44 27 44 35 V54 C44 57 42 58 40 58 H24 C22 58 20 57 20 54 V35 C20 27 28 25 28 19 Z M20 39 H44"/>',
    # задачи
    "Key": '<circle cx="18" cy="32" r="11"/><path d="M29 32 H58 V43 M47 32 V41"/>',
    "Gate": '<path d="M9 57 V25 C9 5 55 5 55 25 V57 M21 13 V57 M32 10 V57 M43 13 V57 M9 37 H55"/>',
    "Flower": f'<circle cx="32" cy="21" r="5" {F}/><path d="M32 16 C26 4 40 4 34 15 M37 19 C48 10 53 23 39 22 M36 25 C46 34 34 41 32 27 M28 25 C22 37 11 28 26 22 M27 18 C13 17 19 4 29 15 M32 38 V59 M32 50 C24 50 20 46 19 41"/>',
    "Frame": f'<path d="M10 7 H54 V57 H10 Z M18 15 H46 V49 H18 Z"/><circle cx="32" cy="27" r="5" {F}/><path d="M23 45 C23 33 41 33 41 45 Z" {F}/>',
    "Burrow": f'<path d="M5 53 C13 26 51 26 59 53 Z"/><ellipse cx="32" cy="47" rx="11" ry="6" {F}/><path d="M14 27 L10 21 M32 21 V13 M50 27 L54 21"/>',
    "Check": '<path d="M11 34 L26 49 L53 16"/>',
    "Circle": f'<circle cx="32" cy="32" r="24"/><circle cx="32" cy="32" r="6" {F}/>',
    "Star": '<path d="M32 7 L39.5 24 L58 26 L44 38 L48 57 L32 47 L16 57 L20 38 L6 26 L24.500 24 Z"/>',
    # события
    "Bell": f'<path d="M12 45 C18 39 17 32 18 26 C20 10 44 10 46 26 C47 32 46 39 52 45 Z M32 14 V8"/><circle cx="32" cy="53" r="4.5" {F}/>',
    "Music": f'<path d="M24 47 V14 L50 9 V42 M24 24 L50 19"/><ellipse cx="17.5" cy="48" rx="7.5" ry="6" {F}/><ellipse cx="43.5" cy="43" rx="7.5" ry="6" {F}/>',
    "Scarecrow": f'<circle cx="32" cy="21" r="6.5" {F}/><path d="M18 15 H46 M25 14 L27 6 H37 L39 14 M32 28 V59 M8 35 H56 M22 35 V48 H42 V35"/>',
    # обучение
    "Ear": '<path d="M17 28 C15 4 49 4 48 27 C47 38 38 38 38 48 C38 59 23 60 22 48 M26 28 C26 17 39 17 39 27 C39 34 31 33 31 41"/>',
    "Hide": f'<path d="M13 7 H51 V52 H13 Z M32 7 V52 M17 52 V58 M47 52 V58"/><circle cx="27" cy="31" r="2.600" {F}/><circle cx="37" cy="31" r="2.600" {F}/>',
}
COLS, CELL = 8, 128
cells = "".join(f'<svg x="{i % COLS * CELL + 8}" y="{i // COLS * CELL + 8}" width="{CELL - 16}" height="{CELL - 16}" viewBox="0 0 64 64" fill="none" stroke="#fff" stroke-width="4.4" stroke-linecap="round" stroke-linejoin="round">{s}</svg>' for i, s in enumerate(ICONS.values()))
assert len(ICONS) <= 32
with tempfile.TemporaryDirectory() as d:
    open(d + "/i.html", "w").write(f'<body style="margin:0;background:transparent"><svg width="1024" height="512" xmlns="http://www.w3.org/2000/svg">{cells}</svg>')
    js = "const {chromium}=require('playwright');(async()=>{const b=await chromium.launch();const p=await b.newPage({viewport:{width:1024,height:512}});await p.goto('file://%s/i.html');await p.screenshot({path:'%s/i.png',omitBackground:true});await b.close()})()" % (d, d)
    subprocess.run(["node", "-e", js], check=True)
    a = np.asarray(Image.open(d + "/i.png").convert("RGBA")).copy()
a[..., :3] = 255  # и под прозрачным белое: иначе при уменьшении по краям вылезает тёмная кайма
os.makedirs(ROOT + "/assets/ui", exist_ok=True)
Image.fromarray(a).save(ROOT + "/assets/ui/Icons.png", optimize=True)
open(ROOT + "/src/shared/Icons.luau", "w", encoding="utf-8").write(
    "-- Сгенерировано tools/icons.py: где на assets/ui/Icons.png какой значок (левый верхний угол клетки)\nreturn {\n\tCell = %d,\n\tAt = {\n" % CELL
    + "".join(f"\t\t{n} = {{ {i % COLS * CELL}, {i // COLS * CELL} }},\n" for i, n in enumerate(ICONS)) + "\t},\n}\n")
if len(sys.argv) > 1:
    v = Image.new("RGBA", (1024, 512), (24, 26, 24, 255)); v.alpha_composite(Image.fromarray(a)); v.convert("RGB").save(sys.argv[1])

# Вертикальные ролики

1080x1920, 30 к/с, звук на месте. Сняты в Blender из карты, модели Садовника и звуков игры: это рендер, а не запись геймплея.

| Файл | О чём | Подпись к посту | Закреплённый комментарий |
|---|---|---|---|
| `nights.mp4` | Один коридор, ночи от 0 до 5 | До какой ночи доживёшь? 🌧️ #roblox #robloxhorror #хоррор #роблокс | Я дошёл до 3-й. Кто больше? |
| `closet.mp4` | Вид из шкафа | Он всё-таки проверяет шкафы… #roblox #robloxhorror #хоррор #роблокс | В шкаф или под кровать? |
| `chase.mp4` | Погоня в лабиринте | Главное правило: не бегать 🏃 #roblox #robloxhorror #хоррор #роблокс | Влево или вправо побежал бы? |

## Пересобрать

```bash
pip install bpy opencv-python-headless OpenEXR pillow scipy numpy
```

```bash
python render.py card frames/card --at 0 --samples 48
```

```bash
python render.py nights frames/nights
```

```bash
python post.py nights frames/nights nights.mp4 --card frames/card
```

Вместо `nights` можно подставить `closet` или `chase`. Рендер продолжает с места остановки. Тексты на экране лежат в `post.py` (`TEXT`), и ради них заново рендерить кадры не нужно. Движения Садовника и камеры в `shots.py`, звук в `audio.py`.

Шрифты Oswald и Amatic SC распространяются по лицензии SIL OFL 1.1.

# Мини-сериал с озвучкой, 5 серий

1080x1920, 24 к/с. Рендер в Blender с новой моделью Садовника и новой картой, а не запись геймплея.

| Серия | Заголовок | О чём |
|---|---|---|
| `ep1` | Лишний на фото | порванный портрет в галерее |
| `ep2` | Это не кроты | норы в саду |
| `ep3` | Пока играет музыка | музыкальная шкатулка в детской |
| `ep4` | Пульса нет | вспышка магния |
| `ep5` | Шестой ряд | замки, записка и грядки |

## Что нужно

- `GAME`: папка с версией игры, где есть новая модель (`tools/blender/anim.py`, `build/map.json`, `build/decor.json`, `build/hub.json`), `PLACE`: собранный из неё `LastGate.rbxlx`.
- `MODELS`: папка с `gardener_game.blend` и `kit.blend` из `tools/blender`, плюс `pull.json` (кадры сцены из `tests/pull.luau` для кровати в детской, каждый второй кадр).
- Голос: по одному mp3 на серию и `words.json` со временем слов: `{"1": [[начало, конец, "слово"], ...]}` (faster-whisper, `word_timestamps`).

## Порядок

```bash
python props.py
```

```bash
python render.py ep1 frames/ep1 --samples 3
```

```bash
python render.py card frames/card --scale 1.5 --samples 32
```

```bash
python post.py ep1 frames/ep1 ep1.mp4 --card frames/card --voice 1.mp3 --words words.json
```

`--stills 1,5.2` вместо ролика сохранит отдельные кадры. Тексты и заголовки в `text.py`, постановка в `eps.py`, звук в `audio.py`. Если голос перезаписан, времена планов в `eps.py` надо подвинуть под него.

Шрифты Caveat и Bad Script распространяются по лицензии SIL OFL 1.1.

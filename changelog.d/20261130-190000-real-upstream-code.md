type: Fixed

**The C packages run their upstream libraries.** `stb_image` decodes PNG, BMP and TGA pixels, `stb_image_write` encodes them, `stb_truetype` gives real metrics and glyph bitmaps, `stb_vorbis` decodes samples, and `miniaudio` resamples and mixes with miniaudio: before, these exports gave a success that did no work.

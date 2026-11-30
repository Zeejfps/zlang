"""Settings-only follow-up: --round dropdown_round1 retains a visual review pass.

Uses the established menu backdrop and sampler, leaving all unrelated previews intact.
"""
import argparse

import numpy as np
from PIL import Image, ImageDraw

from preview import draw_nine, font, TEXT
from preview_menu import OUT, Mock, frames, settings


def review_sheet(f, dest):
    sheet = Image.new('RGB', (1200, 940), '#282027')
    d = ImageDraw.Draw(sheet)
    d.rectangle((600, 0, 1200, 940), fill='#A68A70')
    for col, scale in enumerate((1.5, 2)):
        x = 24 + col*600
        d.text((x, 15), f'{round(scale*720)} sampling / dark and sand', font=font('bold', 20), fill=TEXT)
        y = 62
        for name, w, h in [('dropdown_box',260,30), ('dropdown_hovered',260,30),
                           ('dropdown_list',260,144), ('dropdown_list',180,80)]:
            d.text((x, y), name, font=font('body', 17), fill=TEXT)
            y += 27
            width, height = round(w*scale), round(h*scale)
            tile = np.asarray(sheet.crop((x,y,x+width,y+height)), dtype=float)/255
            draw_nine(tile, f[name], 0, 0, width, height, scale)
            sheet.paste(Image.fromarray(np.uint8(np.clip(tile*255+.5,0,255))), (x,y))
            y += height+28
        d.text((x, y), 'chevron_down / native size', font=font('body',17), fill=TEXT)
        icon = f['chevron_down']['pil']
        icon = icon.resize((round(14*scale),round(10*scale)),Image.Resampling.BILINEAR)
        sheet.paste(icon,(x,y+30),icon)
    sheet.save(dest/'dropdown_stretch.png')
    sheet = Image.new('RGBA', (900, 210), '#352F2C')
    for i,name in enumerate(('toast','dropdown_box','dropdown_hovered','dropdown_list','chevron_down')):
        x = 12+i*180
        ImageDraw.Draw(sheet).text((x,15),name,font=font('body',16),fill=TEXT)
        sheet.alpha_composite(f[name]['pil'],(x,48))
    sheet.convert('RGB').save(dest/'dropdown_contact.png')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--round', default='')
    args = ap.parse_args()
    dest = OUT/args.round
    dest.mkdir(parents=True, exist_ok=True)
    f = frames()
    for h in (1080,1440):
        directory = dest/str(h)
        directory.mkdir(exist_ok=True)
        im = Image.open(OUT/str(h)/'backdrop.png').convert('RGBA')
        im.alpha_composite(Image.new('RGBA', im.size, (11,8,6,112)))
        m = Mock(im,f)
        settings(m)
        m.im.convert('RGB').save(directory/'settings.png')
        m.im.crop(tuple(m.px(v) for v in (648,272,932,520))).convert('RGB').save(directory/'dropdown_detail.png')
        print('wrote', directory/'settings.png', flush=True)
    review_sheet(f, dest)


if __name__ == '__main__':
    main()

"""Menu art mock-ups. Uses preview.draw_nine's exact game sampling and the real fonts.

python engine/slice/assets_src/ui/preview_menu.py [--round NAME] [--screenshot PATH]
All outputs stay inside out/ui_art/menu. Default produces both requested resolutions.
"""
import argparse
import os
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from preview import CONTENT, SLICE, font, draw_nine, TEXT, TITLE, DIM, ACCENT
from make_art import FRAMES, MENU_FRAMES, LANTERN_AT

OUT = Path(SLICE)/'out/ui_art/menu'


class Mock:
    def __init__(self, im, frames):
        self.im = im.convert('RGBA')
        self.s = im.height/720
        self.frames = frames

    def px(self, v):
        return round(v*self.s)

    def nine(self, name, x, y, w, h):
        # Reuse the original straight-alpha sampler on a local destination crop.
        x,y,w,h = [self.px(v) for v in (x,y,w,h)]
        tile=np.asarray(self.im.crop((x,y,x+w,y+h)).convert('RGB'),dtype=float)/255
        draw_nine(tile,self.frames[name],0,0,w,h,self.s)
        self.im.paste(Image.fromarray(np.uint8(np.clip(tile*255+.5,0,255)),'RGB'),(x,y))

    def icon(self,name,x,y):
        src=self.frames[name]['pil']
        size=tuple(self.px(v*.5) for v in src.size)
        self.im.alpha_composite(src.resize(size,Image.Resampling.BILINEAR),(self.px(x),self.px(y)))

    def text(self,label,x,y,size=18,face='body',colour=TEXT,anchor='ls',shadow=False):
        f=font(face,self.px(size))
        xy=(self.px(x),self.px(y))
        if shadow:
            # Work on the actual ink bounds, keeping real-font previews fast at 1440.
            box=ImageDraw.Draw(self.im).textbbox(xy,label,font=f,anchor=anchor)
            margin=self.px(6)
            x0,y0,x1,y1=box[0]-margin,box[1]-margin,box[2]+margin,box[3]+margin
            sh=Image.new('RGBA',(x1-x0,y1-y0))
            ImageDraw.Draw(sh).text((xy[0]-x0,xy[1]-y0+self.s),label,font=f,anchor=anchor,
                                   fill=(11,8,6,255),stroke_width=max(1,self.px(.6)),stroke_fill=(11,8,6,255))
            self.im.alpha_composite(sh.filter(ImageFilter.GaussianBlur(.9*self.s)),(x0,y0))
        ImageDraw.Draw(self.im).text(xy,label,font=f,fill=colour,anchor=anchor)

    def key(self,label,x,y):
        width=max(22,font('bold',self.px(13)).getlength(label)/self.s+12)
        self.nine('keycap',x,y,width,22)
        self.text(label,x+width/2,y+10,13,'bold',(43,29,18),'mm')
        return width

    def rows(self,labels,x,y,width=340,subline=False):
        for i,label in enumerate(labels):
            height=60 if i==0 and subline else 44
            self.nine('menu_hovered' if i==0 else 'menu_normal',x,y,width,height)
            self.text(label,x+24,y+31,26,'title',TEXT,shadow=True)
            if i==0 and subline:
                self.text('Redbrook - Day 1, 14:20',x+24,y+48,14,colour=DIM,shadow=True)
            y+=height+7


def frames():
    out={}
    for name,fn,b,t,e,c,pad in FRAMES:
        im=Image.open(Path(CONTENT)/(name+'.png')).convert('RGBA')
        out[name]=dict(pil=im,border=b,texel=t,pad=pad)
        if not name.startswith('backdrop_') and name not in ('vignette','lantern_glow'):
            out[name]['img']=np.asarray(im,dtype=float)/255
    return out


def background(f,size):
    w,h=size
    out=f['backdrop_sky']['pil'].resize(size,Image.Resampling.BILINEAR)
    for name in ('backdrop_land','backdrop_near'):
        # Source central 94% is visible: 3% gutter on all four sides for parallax.
        src=f[name]['pil']; sw,sh=src.size
        out.alpha_composite(src.resize(size,Image.Resampling.BILINEAR,
                                      box=(.03*sw,.03*sh,.97*sw,.97*sh)))
    factor=w/(1920*.94)
    glow=f['lantern_glow']['pil'].resize((round(256*factor),round(256*factor)),Image.Resampling.BILINEAR)
    gx=(LANTERN_AT[0]-.03*1920)*factor-glow.width/2
    gy=(LANTERN_AT[1]-.03*1080)*factor-glow.height/2
    out.alpha_composite(glow,(round(gx),round(gy)))
    out.alpha_composite(f['vignette']['pil'].resize(size,Image.Resampling.BILINEAR))
    return out


def title(m):
    m.icon('emblem',76,70)
    m.text('The Lost',76,198,64,'title',TITLE,shadow=True)
    m.text('Lantern',76,260,64,'title',TITLE,shadow=True)
    m.nine('title_rule',76,283,350,12)
    m.rows(['Continue','New Game','Load','Settings','Quit'],76,331,340,True)
    x=76
    for label in ('Up','Down'):
        x+=m.key(label,x,658)+5
    m.text('Choose',x+4,674,13,colour=DIM,shadow=True)
    x+=67
    x+=m.key('Enter',x,658)+9
    m.text('Select',x,674,13,colour=DIM,shadow=True)


def load(m):
    m.nine('panel',328,116,624,510)
    m.text('Load',360,168,36,'title',TITLE)
    m.nine('divider',360,183,560,8)
    labels=[('hovered','Redbrook','Day 1, 14:20  ·  Warden’s Outpost','30 Nov 2026'),
            ('selected','The Valley','Day 1, 09:42  ·  The old road','30 Nov 2026'),
            ('normal','Warden’s Outpost','Day 1, 06:15  ·  By the fire','29 Nov 2026'),
            ('normal','Empty slot','','')]
    for i,(state,name,sub,date) in enumerate(labels):
        y=205+i*82
        m.nine('slot_'+state,360,y,560,72)
        m.text(name,377,y+29,23,'title',DIM if not sub else TEXT)
        if sub: m.text(sub,377,y+52,15,colour=DIM)
        m.text(date,902,y+29,14,colour=DIM,anchor='rs')
    m.nine('choice_hovered',678,559,112,34); m.text('Load',734,583,20,'title',TEXT,'ms')
    m.nine('choice_normal',802,559,112,34); m.text('Back',858,583,20,'title',TEXT,'ms')


def settings(m):
    m.nine('panel',310,124,660,482)
    m.text('Settings',343,177,36,'title',TITLE)
    for i,(name,state) in enumerate([('Display','selected'),('Controls','normal'),('Audio','normal')]):
        m.nine('tab_'+state,343+i*145,207,137,36)
        m.text(name,411+i*145,232,18,'title',TITLE if i==0 else TEXT,'ms')
    d=ImageDraw.Draw(m.im)
    d.line([(m.px(480),m.px(243)),(m.px(936),m.px(243))],fill='#140D08',width=m.px(2))
    d.line([(m.px(480),m.px(242)),(m.px(936),m.px(242))],fill='#B4843F',width=max(1,m.px(1)))
    for label,y,value in [('Window mode',303,'Fullscreen'),('Window size',359,'1920 x 1080')]:
        m.text(label,347,y,20)
        name = 'dropdown_hovered' if label == 'Window size' else 'dropdown_box'
        m.nine(name,660,y-23,260,30)
        m.text(value,670,y,20)
        m.icon('chevron_down',897,y-13)
    m.text('Mouse sensitivity',347,415,20)
    m.nine('slider_track',706,401,203,12)
    m.nine('slider_fill',706,401,121,12)
    m.icon('slider_knob',815,396)
    m.text('Invert look',347,471,20)
    m.icon('toggle_off',864,452)
    m.nine('choice_normal',807,540,114,34)
    m.text('Back',864,565,20,'title',TEXT,'ms')
    # Draw the popup last so it occludes the controls below the open box.
    m.nine('dropdown_list',660,366,260,144)
    for i, value in enumerate(('1280 x 720','1600 x 900','1920 x 1080','2560 x 1440')):
        y = 374 + i*32
        m.nine('choice_hovered' if i == 1 else 'choice_normal',668,y,244,32)
        m.text(value,680,y+22,18)
        if i == 2:
            points = [(m.px(x),m.px(y+dy)) for x,dy in ((837,16),(841,20),(848,12))]
            ImageDraw.Draw(m.im).line(points,fill='#140D08',width=m.px(3))
            ImageDraw.Draw(m.im).line(points,fill='#EDC57E',width=m.px(1.5))
            m.text('Current',900,y+22,14,colour=DIM,anchor='rs')


def loading(m):
    m.text('Redbrook',640,543,40,'title',TITLE,'ms',True)
    m.text('Day 1, 06:00',640,573,18,colour=TEXT,anchor='ms',shadow=True)
    m.nine('progress_track',440,600,400,14)
    m.nine('progress_fill',440,600,240,14)
    m.text('Streaming the valley',640,644,15,colour=DIM,anchor='ms',shadow=True)


def pause(m):
    m.nine('panel',50,94,400,536)
    m.text('Paused',82,151,36,'title',TITLE)
    m.nine('divider',80,170,340,8)
    m.rows(['Resume','Save','Load','Settings','Quit to Title','Quit Game'],80,208)
    w=m.key('Esc',82,578)
    m.text('Resume',82+w+8,594,14,colour=DIM)


def widgets(f,size,path):
    w,h=1280,1800
    im=Image.new('RGBA',(w,h),'#282027')
    m=Mock(im,f); m.s=1
    d=ImageDraw.Draw(m.im)
    d.rectangle((640,0,1280,h),fill='#A68A70')
    m.text('Menu kit / 1080 & 1440 sampling below',28,35,24,'title',TITLE)
    cases=[('menu_normal',340,44),('menu_hovered',340,44),('menu_pressed',340,44),
           ('slot_normal',560,72),('slot_hovered',560,72),('slot_selected',560,72),
           ('tab_normal',140,36),('tab_hovered',140,36),('tab_selected',140,36),
           ('title_rule',350,12),('slider_track',300,12),('slider_fill',180,12),
           ('progress_track',400,14),('progress_fill',240,14)]
    for col,scale in enumerate((1.5,2)):
        y=62
        for name,ww,hh in cases:
            m.text(name,24+col*640,y,13,colour=TEXT)
            # Use the actual runtime sample scale, with width compressed only for sheet placement.
            tile=np.asarray(m.im.crop((24+col*640,y+8,616+col*640,y+8+round(hh*scale))).convert('RGB'),dtype=float)/255
            draw_nine(tile,f[name],0,0,min(592,round(ww*scale)),round(hh*scale),scale)
            m.im.paste(Image.fromarray(np.uint8(tile*255+.5)),(24+col*640,y+8))
            y+=round(hh*scale)+29
    m.im.convert('RGB').save(path/'widget_stretch.png')
    # A separate atlas includes every widget beside the established HUD's panel and choice.
    names=['panel','choice_hovered','divider','keycap']+[x[0] for x in MENU_FRAMES if not x[0].startswith('backdrop_') and x[0] not in ('vignette','lantern_glow')]
    sheet=Image.new('RGBA',(1000,((len(names)+3)//4)*180),'#352F2C')
    for i,name in enumerate(names):
        x,y=20+(i%4)*250,14+(i//4)*180
        ImageDraw.Draw(sheet).text((x,y),name,font=font('bold',17),fill=TEXT)
        src=f[name]['pil'].copy(); src.thumbnail((220,132),Image.Resampling.LANCZOS)
        sheet.alpha_composite(src,(x,y+28))
    sheet.convert('RGB').save(path/'contact_sheet.png')


def main():
    ap=argparse.ArgumentParser(); ap.add_argument('--round',default=''); ap.add_argument('--screenshot')
    args=ap.parse_args(); dest=OUT/args.round; dest.mkdir(parents=True,exist_ok=True)
    f=frames()
    candidates=[Path(args.screenshot)] if args.screenshot else [
        Path(SLICE)/'out/compare/ui/before_1080/02_prompt.png',
        *[root/'engine/slice/out/window_end.png' for root in Path(SLICE).parents],
        *[root/'engine/slice/out/compare/before/01_start.png' for root in Path(SLICE).parents]]
    shot=next((p for p in candidates if p.exists()),None)
    if shot is None: raise FileNotFoundError('Pass --screenshot with an existing game screenshot')
    for h in (1080,1440):
        size=(h*16//9,h); directory=dest/str(h); directory.mkdir(exist_ok=True)
        bg=background(f,size)
        bg.convert('RGB').save(directory/'backdrop.png')
        for name,fn in [('title',title),('load',load),('settings',settings),('loading',loading),('pause',pause)]:
            if name=='pause':
                im=Image.open(shot).convert('RGBA').resize(size,Image.Resampling.LANCZOS)
                im.alpha_composite(f['vignette']['pil'].resize(size,Image.Resampling.BILINEAR))
            else:
                im=bg.copy()
                if name in ('load','settings'): im.alpha_composite(Image.new('RGBA',size,(11,8,6,112)))
            m=Mock(im,f); fn(m); m.im.convert('RGB').save(directory/(name+'.png'))
            print('wrote',directory/(name+'.png'),flush=True)
        # Text, brass corner and foreground lantern close-ups for visual judgement.
        im=Image.open(directory/'title.png')
        im.crop((round(45*h/720),round(65*h/720),round(455*h/720),round(612*h/720))).save(directory/'title_detail.png')
        im.crop((round(1002*h/720),round(260*h/720),round(1110*h/720),round(415*h/720))).resize((432,620)).save(directory/'lantern_detail.png')
        im=Image.open(directory/'settings.png')
        im.crop((round(308*h/720),round(122*h/720),round(495*h/720),round(190*h/720))).resize((748,272)).save(directory/'panel_detail.png')
    widgets(f,1080,dest)
    (dest/'screenshot_source.txt').write_text(str(shot.resolve())+'\n',encoding='utf-8')


if __name__=='__main__': main()

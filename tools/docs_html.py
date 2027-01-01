#!/usr/bin/env python3
"""Доки проєкту → HTML, з якого Google Диск робить документи. Запуск: python3 tools/docs_html.py <куди>. Потрібен пакет markdown."""
import datetime,markdown,re,hashlib,os,glob,sys
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/'; O=(sys.argv[1] if len(sys.argv)>1 else '/tmp/docs').rstrip('/')+'/'; os.makedirs(O,exist_ok=True)
DAY=datetime.date.today().strftime('%d.%m.%Y')
rd=lambda p:open(R+p).read()
have=sorted({re.sub(r'_\d+$','',os.path.splitext(os.path.basename(f))[0]) for e in('wav','ogg','mp3') for f in glob.glob(R+'assets/sounds/*.'+e)})
need=[x for l in re.findall(r'^\| (`.*?) \|',rd('assets/sounds/СПИСОК.md'),re.M) for x in re.findall(r'`(\w+)`',l)]
auth=rd('assets/sounds/АВТОРИ.md'); src=auth.split('## Дописати')[0]
nosrc=[h for h in have if not re.search(r'\b'+h+r'(_\d)?\b',src)]
miss=[n for n in need if n not in have]
print('є',have,'\nбрак',miss,'\nбез джерела',nosrc)
snd='# Звуки: що треба й куди класти\n\n## Що вже є\n\nЄ файли: '+', '.join(have)+'.\n\n**Бракує:** '+', '.join(miss)+'.\n\n**Є, але не записано, звідки взято:** '+', '.join(nosrc)+'. Перш ніж викладати гру, це треба заповнити.\n\n'+re.sub(r'^# .*','## Куди й що класти',rd('assets/sounds/СПИСОК.md'),count=1).replace('\n## Разові','\n### Разові').replace('\n## Фонові','\n### Фонові')+'\n\n'+re.sub(r'^# ','## ',src,count=1)
play=rd('docs/PLAY.txt').splitlines(); out=['# Як запустити гру (для друзів і тестерів)','']
for l in play[1:]:
    if re.match(r'(WINDOWS|MACOS|LINUX)',l): out+=['## '+l,'']
    else: out.append(l.strip()+('\n' if not re.match(r'\d',l) else ''))
D={
'1_nomad':(rd('models/ЧИТАЙ.md').replace('Поклади сюди файл','Поклади в теку `models/` проєкту файл').replace('# Моделі, зліплені руками','# Nomad: як ліпити моделі для гри',1),'models/ЧИТАЙ.md'),
'2_ui':(rd('ІНТЕРФЕЙС.md').replace('# Як самому правити інтерфейс бою','# Інтерфейс: картинки, іконки, курсори, редактор карт',1),'ІНТЕРФЕЙС.md'),
'3_sound':(snd,'assets/sounds/СПИСОК.md і АВТОРИ.md'),
'9_voices':(rd('assets/voices/ЧИТАЙ.md').replace('Поклади файл у цю теку','Поклади файл у теку `assets/voices/` проєкту').replace('# Голоси загонів','# Голоси загонів: що записати',1),'assets/voices/ЧИТАЙ.md'),
'10_tw':(rd('docs/TOTAL_WAR.md'),'docs/TOTAL_WAR.md'),
'4_data':(rd('data/ЧИТАЙ.md'),'data/ЧИТАЙ.md'),
'5_tech':(rd('README.md'),'README.md'),
'6_rules':(rd('CLAUDE.md'),'CLAUDE.md'),
'0_hands':(rd('docs/РУКАМИ_БОЇ.md').replace('- [ ] ','- ☐ ').replace('- [x] ','- ☑ '),'docs/РУКАМИ_БОЇ.md'),
'7_ideas':(rd('ІДЕЇ.md'),'ІДЕЇ.md'),
'11_hands':(rd('docs/РУКАМИ.md').replace('- [ ] ','- ☐ ').replace('- [x] ','- ☑ '),'docs/РУКАМИ.md'),
'8_play':('\n'.join(out),'docs/PLAY.txt')}
def html(md,note):
    # список одразу після абзацу — додати порожній рядок
    L=[];code=False
    for l in md.split('\n'):
        if l.startswith('```'): code=not code
        li=re.match(r'\s*([-*]|\d+\.) ',l)
        if li and not code and L and L[-1].strip() and not re.match(r'\s*([-*]|\d+\.) |\s{2,}',L[-1]): L.append('')
        L.append(l)
    h=markdown.markdown('\n'.join(L),extensions=['tables','fenced_code','sane_lists'])
    h=re.sub(r'<pre><code[^>]*>(.*?)</code></pre>',lambda m:'<p style="margin-top:4pt;margin-bottom:9pt;font-family:Roboto Mono;font-size:9pt;background-color:#f1f3f4">'+m.group(1).rstrip('\n').replace(' ','&nbsp;').replace('\n','<br>')+'</p>',h,flags=re.S)
    h=h.replace('<code>','<span style="font-family:Roboto Mono;font-size:10pt;color:#7a3e00">').replace('</code>','</span>')
    h=h.replace('<table>','<table style="border-collapse:collapse;width:100%">')
    h=re.sub(r'<(td|th)(?: style="[^"]*")?>',lambda m:f'<{m.group(1)} style="border:1px solid #bbb;padding:5px;vertical-align:top;'+('background-color:#eeeae0;font-weight:bold;text-align:left' if m.group(1)=='th' else '')+'">',h)
    h=re.sub(r'(?<=>)\n(?=<)','',h)
    h=h.replace('<p>','<p style="margin-top:4pt;margin-bottom:9pt;line-height:1.2">').replace('<li>','<li style="margin-bottom:3pt">').replace('</table>','</table><p style="font-size:5pt;margin:0">&nbsp;</p>')
    if note: h=h.replace('</h1>',f'</h1><p style="color:#777777;font-size:9pt;margin-bottom:10pt">Копія на {DAY}. Головна версія — у проєкті, файл {note}: правки в цьому документі до гри не потрапляють.</p>',1)
    return '<html><head><meta charset="utf-8"></head><body style="font-family:Arial;font-size:11pt">'+h+'</body></html>'
if __name__=='__main__':
    for k,(m,n) in D.items():
        b=html(m,n).encode(); open(O+k+'.html','wb').write(b); print(k,len(b),hashlib.sha256(b).hexdigest())
    b=open(R+'models/mannequin.glb','rb').read(); open(O+'mannequin.glb','wb').write(b); print('mannequin.glb',len(b),hashlib.sha256(b).hexdigest())
    b=open(R+'docs/balance.xlsx','rb').read(); open(O+'balance.xlsx','wb').write(b); print('balance.xlsx',len(b),hashlib.sha256(b).hexdigest())

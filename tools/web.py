# Personnalise la version web (titre, plein écran iPhone, couleurs) après `flutter create`.
import json, re
p = 'web/index.html'
s = open(p, encoding='utf-8').read()
s = re.sub(r'<title>.*?</title>', '<title>Danxomè</title>', s, flags=re.S)
s = re.sub(r'<meta name="description"[^>]*>', '<meta name="description" content="Danxomè, le jeu de cartes des rois du Bénin.">', s)
s = re.sub(r'<meta name="apple-mobile-web-app-title"[^>]*>', '<meta name="apple-mobile-web-app-title" content="Danxomè">', s)
s = s.replace('content="black"', 'content="black-translucent"')
extra = ('<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover">\n'
         '  <meta name="theme-color" content="#120C08">\n'
         '  <meta name="mobile-web-app-capable" content="yes">\n'
         '  <style>html,body{background:#120C08;margin:0;height:100%;overscroll-behavior:none}</style>\n')
s = s.replace('<head>', '<head>\n  ' + extra, 1)
open(p, 'w', encoding='utf-8').write(s)
m = json.load(open('web/manifest.json', encoding='utf-8'))
m.update({'name': 'Danxomè', 'short_name': 'Danxomè', 'description': 'Le jeu de cartes des rois du Bénin',
          'background_color': '#120C08', 'theme_color': '#120C08', 'display': 'fullscreen', 'orientation': 'portrait',
          'start_url': '.'})
json.dump(m, open('web/manifest.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=2)
print('web ok')

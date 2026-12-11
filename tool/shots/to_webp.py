"""Bildschirmfotos für die Webseite verkleinern: build/shots/site-<name>-<lang>.png → website/public/assets/shot-<name>-<lang>.webp"""
import glob, os
from PIL import Image
for f in glob.glob('build/shots/site-*.png'):
    name = os.path.basename(f)[5:-4]
    Image.open(f).convert('RGB').resize((420, 909), Image.LANCZOS).save(f'website/public/assets/shot-{name}.webp', 'WEBP', quality=82, method=6)
    print('shot-' + name + '.webp')

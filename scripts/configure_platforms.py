from pathlib import Path
import xml.etree.ElementTree as E
ns='http://schemas.android.com/apk/res/android'
E.register_namespace('android',ns)
p=Path('android/app/src/main/AndroidManifest.xml')
tree=E.parse(p)
root=tree.getroot()
for name in ['android.permission.INTERNET','android.permission.CAMERA']:
    if not any(x.get('{'+ns+'}name')==name for x in root.findall('uses-permission')):
        root.insert(0,E.Element('uses-permission',{'{'+ns+'}name':name}))
root.find('application').set('{'+ns+'}label','جرد السنتر الصيني')
tree.write(p,encoding='utf-8',xml_declaration=True)

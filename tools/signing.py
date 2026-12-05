"""Branche la signature de release fixe (tools/danxome-release.p12) si le secret SIGN_PASS est présent."""
import os, re, sys

pw = os.environ.get('SIGN_PASS', '').strip()
if not pw:
    print('SIGN_PASS absent : signature debug (à éviter en production)')
    sys.exit(0)

ks = os.path.abspath('tools/danxome-release.p12')
kts = 'android/app/build.gradle.kts'
groovy = 'android/app/build.gradle'

if os.path.exists(kts):
    p = kts; s = open(p).read()
    cfg = f'''
    signingConfigs {{
        create("release") {{
            storeFile = file("{ks}")
            storePassword = System.getenv("SIGN_PASS")
            keyAlias = "danxome"
            keyPassword = System.getenv("SIGN_PASS")
            storeType = "PKCS12"
        }}
    }}
'''
    s = s.replace('    buildTypes {', cfg + '    buildTypes {', 1)
    s = re.sub(r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)', 'signingConfig = signingConfigs.getByName("release")', s)
else:
    p = groovy; s = open(p).read()
    cfg = f'''
    signingConfigs {{
        release {{
            storeFile file("{ks}")
            storePassword System.getenv("SIGN_PASS")
            keyAlias "danxome"
            keyPassword System.getenv("SIGN_PASS")
            storeType "PKCS12"
        }}
    }}
'''
    s = s.replace('    buildTypes {', cfg + '    buildTypes {', 1)
    s = re.sub(r'signingConfig\s+signingConfigs\.debug', 'signingConfig signingConfigs.release', s)
open(p, 'w').write(s)
print('Signature release configurée dans', p)

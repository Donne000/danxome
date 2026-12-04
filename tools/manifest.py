p = 'android/app/src/main/AndroidManifest.xml'
s = open(p).read()
f = '''    <intent-filter>
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="danxome"/>
            </intent-filter>
            <meta-data android:name="flutter_deeplinking_enabled" android:value="false"/>
        </activity>'''
s = s.replace('</activity>', f, 1)
open(p, 'w').write(s)

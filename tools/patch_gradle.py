# Patches the generated Android gradle file (used by the GitHub build).
# - minSdk 29, NDK version for newer plugins
# - adds PDFBox library
# - turns OFF R8 code shrinking (it breaks PDFBox: missing JPEG2000 classes)
import sys, re, glob
app = sys.argv[1]
files = glob.glob(app + "/android/app/build.gradle.kts") + glob.glob(app + "/android/app/build.gradle")
f = files[0]
s = open(f).read()
kts = f.endswith(".kts")
s = s.replace("flutter.minSdkVersion", "29")
s = s.replace("flutter.ndkVersion", '"27.0.12077973"')
if kts:
    s = re.sub(r'(signingConfig\s*=\s*signingConfigs\.getByName\("debug"\))',
               r'\1\n            isMinifyEnabled = false\n            isShrinkResources = false', s, count=1)
else:
    s = re.sub(r'(signingConfig\s+signingConfigs\.debug)',
               r'\1\n            minifyEnabled false\n            shrinkResources false', s, count=1)
s += '\ndependencies {\n    implementation("com.tom-roush:pdfbox-android:2.0.27.0")\n}\n'
open(f, "w").write(s)
print("patched", f)
print(s)

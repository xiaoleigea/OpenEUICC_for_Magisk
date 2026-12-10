set -e
source mysercetfile
echo 0 > flag_change
gh config set -h github.com git_protocol https
echo "$repo_openeuicc_github_token_t" | gh auth login --with-token
gh repo clone xiaoleigea/OpenEUICC_for_Magisk
cd OpenEUICC_for_Magisk
recorded_commit=`cat commit-openeuicc`
date > .temp
git config --global user.name "xiaoleigea"
git config --global user.email "xiaoleigea@users.noreply.github.com"
git add .temp
git commit -m "useless file"
git remote set-url origin https://x-access-token:$repo_openeuicc_github_token_t@github.com/xiaoleigea/OpenEUICC_for_Magisk.git
git push origin main
cd ..
git clone https://gitea.angry.im/PeterCxy/OpenEUICC.git
cd OpenEUICC
now_commit=`git rev-parse HEAD`
now_commit_short=`git rev-parse --short HEAD`
cd ../OpenEUICC_for_Magisk
if [ "$now_commit" != "$recorded_commit" ]
then
  echo 1 > ../flag_change
  echo "$now_commit" > commit-openeuicc
  git add commit-openeuicc
  git commit -m "Update the latest commit hash of OpenEUICC"
  git remote set-url origin https://x-access-token:$repo_openeuicc_github_token_t@github.com/xiaoleigea/OpenEUICC_for_Magisk.git
  git push origin main
  cd ../OpenEUICC
  mkdir -p ~/.android
  if [ ! -f ~/.android/debug.keystore ]; then
    keytool -genkeypair -v -keystore ~/.android/debug.keystore -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -storepass android -keypass android -dname "CN=Android Debug,O=Android,C=US"
  fi
  echo "$key_file_openeuicc_base" | base64 -d > openeuicc.jks
  echo "$key_file_keystore_properties_half_base" | base64 -d > keystore.properties
  nowpath=`pwd`
  echo "storeFile=""$nowpath""/openeuicc.jks" >> keystore.properties
  git submodule update --init
  # 配置 Gradle init script：添加阿里云镜像源 + HTTP 重试
  cat > ~/init.gradle <<'EOF'
allprojects {
    buildscript {
        repositories {
            maven { url 'https://maven.aliyun.com/repository/public' }
            maven { url 'https://maven.aliyun.com/repository/gradle-plugin' }
            mavenCentral()
            google()
            gradlePluginPortal()
        }
    }
    repositories {
        maven { url 'https://maven.aliyun.com/repository/public' }
        mavenCentral()
        google()
    }
}
EOF
  export GRADLE_OPTS="-Dorg.gradle.internal.http.connectionTimeout=60000 -Dorg.gradle.internal.http.socketTimeout=60000"
  retry_gradle() {
    local max=$1; shift
    local attempt=1
    while [ $attempt -le $max ]; do
      echo "Gradle attempt $attempt/$max: $*"
      if ./gradlew -I ~/init.gradle "$@"; then
        return 0
      fi
      echo "FAILED. Waiting 30s before retry..."
      sleep 30
      attempt=$((attempt+1))
    done
    echo "Gradle build failed after $max attempts"
    return 1
  }
  retry_gradle 3 :app:assembleRelease
  retry_gradle 3 :app-unpriv:assembleRelease
  cd ..
  mkdir module_magisk_output
  mkdir output
  touch output/magisk_module_filename
  touch output/apk_unpriv_filename
  touch output/release_bodyfile
  touch output/version_str_commit
  outmeta=`cat OpenEUICC/app/build/outputs/apk/release/output-metadata.json`
  outmeta_un=`cat OpenEUICC/app-unpriv/build/outputs/apk/release/output-metadata.json`
  str_keyword_1="\"version\": "
  str_keyword_2="\"versionCode\": "
  str_keyword_3="\"versionName\": \""
  version_t1=${outmeta#*$str_keyword_1}
  version_t2=${version_t1%%,*}
  versioncode_t1=${outmeta#*$str_keyword_2}
  versioncode=${versioncode_t1%%,*}
  version=$version_t2"("$versioncode")"
  versionname_t1=${outmeta_un#*$str_keyword_3}
  versionname_t2=${versionname_t1%%\"*}
  versionname="app-"$versionname_t2"-release.apk"
  echo "=== APK dir listing ==="
  ls -la OpenEUICC/app-unpriv/build/outputs/apk/release/
  echo "=== output-metadata.json (unpriv) ==="
  cat OpenEUICC/app-unpriv/build/outputs/apk/release/output-metadata.json
  unpriv_apk=$(grep -o '"outputFile"[[:space:]]*:[[:space:]]*"[^"]*\.apk"' OpenEUICC/app-unpriv/build/outputs/apk/release/output-metadata.json | head -n 1 | sed 's/.*"outputFile"[[:space:]]*:[[:space:]]*"\([^"]*\.apk\)".*/\1/')
  echo "Extracted unpriv APK from metadata: $unpriv_apk"
  if [ -z "$unpriv_apk" ] || [ ! -f "OpenEUICC/app-unpriv/build/outputs/apk/release/$unpriv_apk" ]; then
    unpriv_apk=$(find OpenEUICC/app-unpriv/build/outputs/apk/release/ -name '*.apk' -type f | head -n 1)
    echo "Fallback find result: $unpriv_apk"
  fi
  [ -z "$unpriv_apk" ] && { echo "ERROR: cannot find unpriv APK"; exit 1; }
  cp "OpenEUICC/app-unpriv/build/outputs/apk/release/$unpriv_apk" output/$versionname
  cp -R OpenEUICC_for_Magisk/magisk-module/META-INF module_magisk_output
  cp -R OpenEUICC_for_Magisk/magisk-module/system module_magisk_output
  cp OpenEUICC_for_Magisk/magisk-module/customize.sh module_magisk_output
  cp OpenEUICC_for_Magisk/magisk-module/uninstall.sh module_magisk_output
  str_module_prop_t1=`cat OpenEUICC_for_Magisk/magisk-module/module.prop.temp`
  str_module_prop_t2=${str_module_prop_t1/openeuiccversion/$version}
  str_module_prop=${str_module_prop_t2/openeuiccversioncode/$versioncode}
  echo "$str_module_prop" > module_magisk_output/module.prop
  mkdir -p module_magisk_output/system/system_ext/priv-app/OpenEUICC
  cp OpenEUICC/app/build/outputs/apk/release/app-release.apk module_magisk_output/system/system_ext/priv-app/OpenEUICC/OpenEUICC.apk
  rm module_magisk_output/system/system_ext/etc/permissions/privapp_whitelist_im.angry.openeuicc.xml
  cp OpenEUICC/privapp_whitelist_im.angry.openeuicc.xml module_magisk_output/system/system_ext/etc/permissions/privapp_whitelist_im.angry.openeuicc.xml
  cd module_magisk_output
  modulefilename="OpenEUICC-Magisk_module-"$version".zip"
  zip -q -r $modulefilename *
  cd ..
  cp module_magisk_output/$modulefilename output
  echo $modulefilename > output/magisk_module_filename
  echo $versionname > output/apk_unpriv_filename
  echo -e "This release is automatically generated by GitHub Actions.\nUpdate to the commit with hash "$now_commit" of OpenEUICC repository." > output/release_bodyfile
  echo "$version""-""$now_commit_short" > output/version_str_commit
  updatejsontemp_t1=`cat OpenEUICC_for_Magisk/magisk-module/updateJson.temp`
  updatejsontemp_t2=${updatejsontemp_t1/versionstring/$version}
  updatejsontemp_t3=${updatejsontemp_t2/versioncodeint/$versioncode}
  releasemodulefilename="OpenEUICC-Magisk_module-"$version_t2"."$versioncode".zip"
  updatejsontemp=${updatejsontemp_t3/OpenEUICC_Magisk_module_filename/$releasemodulefilename}
  updatejson_now=`cat OpenEUICC_for_Magisk/magisk-module/updateJson`
  if [ "$updatejsontemp" != "$updatejson_now" ]
  then
    cd OpenEUICC_for_Magisk
    echo "$updatejsontemp" > magisk-module/updateJson
    git add magisk-module/updateJson
    git commit -m "Update info for the latest version"
    git remote set-url origin https://x-access-token:$repo_openeuicc_github_token_t@github.com/xiaoleigea/OpenEUICC_for_Magisk.git
    git push origin main
    cd magisk-module
    cp updateJson update.json
    cd ..
    git add magisk-module/update.json
    git commit -m "Update info for the latest version"
    git remote set-url origin https://x-access-token:$repo_openeuicc_github_token_t@github.com/xiaoleigea/OpenEUICC_for_Magisk.git
    git push origin main
  fi
fi


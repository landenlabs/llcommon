@echo off
@rem DosKey alias 

:: @echo ----[BEGIN] c:\opt\bin\DosKeySetup.bat 
set bindir=c:\opt\bin


doskey winmerge=c:\opt\util\WinMerge\WinMergeU.exe $*
:: doskey xnview=c:\opt\art\XnViewMP\xnviewmp.exe $*
:: see xnview.bat
doskey magick=c:\opt\art\ImageMagick\magick.exe $*
doskey convert=c:\opt\art\ImageMagick\magick.exe $*
doskey vc=c:\opt\dev\vscode\bin\code $*
doskey ne=C:\opt\util\notepad\notepad++.exe $*
doskey 7z=c:\opt\disk\7zip\7z.exe $*

set msbuild=C:\Program Files\Microsoft Visual Studio\18\Community\MSBuild\Current\Bin\MSBuild.exe
doskey msbuild="C:\PROGRA~1\Microsoft Visual Studio\18\Community\MSBuild\Current\Bin\MSBuild.exe" $*

doskey find=c:\opt\dev\gnu\bin\find $*
doskey file=C:\opt\dev\cygwin\bin\file.exe $*

@rem doskey ls=ld $*
@rem doskey mv=lm $*
@rem doskey cp=lc $*
@rem doskey rm=lr $*
doskey cat=type $*
doskey tcsh=c:\opt\dev\cygwin\bin\tcsh.exe
doskey hist=doskey /history
doskey alias=doskey /macros

@rem ### AWS cloud ssh
doskey awsssh=perl c:\opt\wsi-media-web-deploy\scripts\ssh.pl

doskey go-atak=cd \opt\android\atak\atak-plugin-investigation\twc-civ
doskey go-wxdata=cd \opt\android\auto\max-auto-android-wxdata
doskey go-auto=cd \opt\android\auto\max-auto-android-app
doskey go-android=cd \opt\android
doskey go-notes=cd \opt\notes22
doskey go-bin=cd \opt\bin
doskey go-dev=cd \opt\dev
doskey go-data=cd \opt\android\auto\max-auto-android-wxdata
doskey go-opt=cd \opt
doskey go-projects=cd \opt\projects
doskey go-home=cd %USERPROFILE%
doskey go-download=cd %USERPROFILE%\Downloads
doskey go-emulator=cd C:\Users\DennisLang\AppData\Local\Android\Sdk\emulator

doskey cd2=cd ..\..
doskey cd3=cd ..\..\..
doskey cd4=cd ..\..\..\..


@rem GIT
doskey gitadd        =git add $*
doskey gitbranch     =git branch $*
doskey gitcomit      =git commit $*
doskey gitcheckout   =git checkout $*
doskey gitmerge      =git merge $*
doskey gitpush       =git push $*
doskey gitstatus     =git status $*
doskey gitlog   =git log --pretty=format:'%h%x09%an%x09%ad%x09%s'
doskey gitlog   =git log --pretty=format:'%%h%%x09%%an%%x09%%ad%%x09%%s'
doskey gitloggraph   =git log --graph --all
@rem doskey gitdif   = git difftool -x filemerge
@rem doskey gitdif   = git difftool --tool=diffmerge
@rem doskey gitdif   = git difftool --tool=meld
doskey gitdifX       =git difftool -x xxdiff $*
doskey gitdifO       =git difftool -x opendiff $*
doskey gitdifV       =git difftool -x codeDiff $*
doskey gitdif        =git difftool -y -x studioDiff.bat $*
doskey git1dayDiff   =git diff --name-only "'@{1 day ago}'" $*
doskey gitshowpend   =git show --name-only HEAD $*
doskey git-branches  =git for-each-ref --format="%%(committerdate) : %%(authorname) : %%(refname)" --sort=committerdate ^| grep refs/remotes ^| tr ":" "\t"
doskey gitlistCommit =git show --stat $*  				# list files in commit
doskey gitlistRange  =git show --stat --oneline $*   	# beforeFirstCommit..LastCommit or   firstCommit firstCommit..LastCommit
doskey gitshow       =git remote show origin
doskey gitshow-br-color =git for-each-ref --sort=committerdate refs/heads/ --format="%%(HEAD) %%(color:yellow)%%(refname:short) : %%(color:red)%%(objectname:short) : %%(authorname) : %%(color:green)%%(committerdate:relative)%%(color:reset)  : %%(contents:subject)"
doskey gitshow-br-table =git for-each-ref --sort=committerdate refs/heads/ --format="%%(HEAD) %%(refname:short) : %%(objectname:short) : %%(authorname) : %%(committerdate:relative): %%(contents:subject)" ^| column.exe -t -s ":"
doskey gitclean      =git gc --aggressive
doskey gitclean-branch =git fetch --prune

set emulator=C:\Users\DennisLang\AppData\Local\Android\Sdk\emulator\emulator.exe
doskey emulator-list = start /b %emulator% -list-avds
doskey emulator-clean = lr $* -rf c:\Users\DennisLang\.android\avd\*\tmpAdbCmds\ 
doskey start-auto-30 = start /b %emulator% -avd Auto-30-playstore $*
doskey start-auto-32 = start /b %emulator% -avd Auto-32-playstore $*
doskey start-polstar2-29 = start /b %emulator% -avd Polestar2-29 $*
doskey start-gm-suv-30 = start /b %emulator% -avd GM-suv-30 $*

doskey gr=gradlew.bat  $*
doskey kill-java = taskkill /IM java.exe /F



set adb=C:\Users\DennisLang\AppData\Local\Android\Sdk\platform-tools\adb.exe
doskey adbtrace = python C:\opt\android\scripts\app_build-dos.py trace

@rem    doskey run-rule-test './gradlew :sample:testDebug --parallel --tests \*.RE_TestRules'
@rem    
doskey listapk         = lf -s -tm -~ -R -F=*apk -F=*.aab
doskey listaar         = lf -s -tm -~ -R -F=*aar
doskey listexe         = lf -s -tm -~ -R -F=*exe
doskey list            = lf -s -tm -~ -R -F=*$* 
doskey listavds        = C:\Users\DennisLang\AppData\Local\Android\Sdk\emulator\emulator.exe -list-avds
doskey apptool         = python c:\opt\bin\app_build-dos.py  $*

@rem    doskey adbstart      '~/android/scripts/adb-start.csh '
@rem    doskey adbcrash      '~/android/scripts/adb-crash.csh '
@rem    doskey adbstarth     'adb shell am start -n twc.car.dual.hr/twc.car.hybrid.activities.FirstActivity'
doskey adbstop       = adb-stop.bat $*
doskey adbinfo       = adb-info.bat $*
doskey adbuninstall  = adb-uninstall.bat $*
doskey adbcache      = adb-cache.bat $*
@rem    
@rem    doskey adbinstall    'apptool install '
doskey adbins        = %adb% install -r -t -d -i com.android.vending  $*
doskey adbinsemul    = %adb%  -s emulator-5554 install -r -t -d -i com.android.vending  $*
doskey adbdev        = %adb%  devices -l $*
doskey adblog        = %adb%  logcat -v color $*
doskey adbclear      = adb-clear.bat $*
@rem    doskey adbconn       'adb connect 192.168.68.57'
@rem    doskey adbkillemu    'killall qemu-system-x86_64'
doskey adbkill       = %adb%  kill-server 
doskey adbwatch      = watch %adb% devices -l
@rem doskey adbhud        = C:\Users\DennisLang\AppData\Local\Android\Sdk\extras\google\auto\desktop-head-unit.exe --usb
doskey adbnight      = %adb% shell "cmd uimode night yes"
doskey adbday        = %adb% shell "cmd uimode night no"
doskey adbrotateOff  = %adb% shell content insert --uri content://settings/system --bind name:s:accelerometer_rotation --bind value:i:0
doskey adbport       = %adb% shell content insert --uri content://settings/system --bind name:s:user_rotation --bind value:i:0
doskey adbland       = %adb% shell content insert --uri content://settings/system --bind name:s:user_rotation --bind value:i:1
doskey adbtest       = %adb% shell setprop  log.tag.WXTEST DEBUG
doskey adblive       = %adb% shell setprop  log.tag.WXTEST INFO
doskey showPhone     = \opt\dev\scrcpy\scrcpy
doskey adbShowPhone  = \opt\dev\scrcpy\scrcpy
@rem    doskey andVersion    'aapt dump badging '
doskey adbrotate     = %adb% shell settings put system user_rotation 3
doskey adbstep       = %adb% shell dumpsys activity service com.google.android.apps.automotive.templates.host/com.android.car.libraries.templates.host.RendererService debug_overlay

doskey toBase64=powershell "[convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(\"$*\"))"
doskey fromBase64=powershell "[Text.Encoding]::UTF8.GetString([convert]::FromBase64String(\"$*\"))"
doskey hex=powershell Format-Hex -Path $*

:: @echo ----[END] c:\opt\bin\DosKeySetup.bat 
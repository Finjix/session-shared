@echo off
rem session-shared bootstrap for Windows. Run it from the project folder or by full path:
rem   ss.cmd init            install into this project (once, by whoever deploys it)
rem   ss.cmd join ^<name^>     become a member: branch ^<name^> + worktree users\^<name^>\
rem Afterwards use "git ss <command>" inside your worktree.
setlocal
set "SS_ROOT_HINT=%~dp0"
pushd "%~dp0" || exit /b 1
git -c safe.directory=* -c "alias.ssx=!sh .session-shared/bin/ss" ssx %*
set "SS_RC=%ERRORLEVEL%"
popd
exit /b %SS_RC%

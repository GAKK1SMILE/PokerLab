#!/usr/bin/env python3
"""Exercise the real update entry points against a temporary local Git server."""
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile

SOURCE = Path(__file__).resolve().parent
URL = "https://github.com/GAKK1SMILE/PokerLab.git"

# The wrappers never invoke GitHub, Swift or Launch Services. A second barrier
# (GIT_ALLOW_PROTOCOL=file) prevents the real git from using a network transport.
TOOLS = r'''#!/usr/bin/env python3
import json, os, shutil, subprocess, sys
from pathlib import Path
args = sys.argv[1:]
root = Path(os.environ["SIM_ROOT"])
bare = root / "remote.git"
fault = os.getenv("FAULT", "")
tool = Path(sys.argv[0]).name
git = os.environ["REAL_GIT"]
def event(name):
    with (root / "trace").open("a") as file:
        print(name, file=file)
    if fault == name:
        sys.exit(2)
if tool == "git":
    if args[0] == "commit": event("commit")
    if "push" in args:
        event("push")
        if "--force" in args or "-f" in args or any(x.startswith("+") for x in args):
            event("force")
            sys.exit(2)
        args = [str(bare) if x == os.environ["TARGET_URL"] else x for x in args]
        args = ["-c", "remote.origin.pushurl="+bare.as_uri()] + args
    os.execv(git, [git] + args)
if tool == "gh":
    event("gh")
    if fault == "offline": sys.exit(1)
    route = next((x.lstrip("/") for x in args if x.lstrip("/").startswith(("user","repos/"))), "")
    account = {"login":"GAKK1SMILE", "type":"User", "id":230005113}
    if route == "user":
        result = account if fault!="account" else {"login":"Other", "type":"User", "id":123}
    elif route == "repos/GAKK1SMILE/PokerLab":
        result = {"id":1514058956, "full_name":"GAKK1SMILE/PokerLab", "owner":account,
                  "private":fault!="public", "visibility":"public" if fault=="public" else "private",
                  "default_branch":"main", "permissions":{"push":True,"admin":True}}
        if fault=="different-id": result["id"] = 42
    elif route == "repos/GAKK1SMILE/PokerLab/git/ref/heads/main":
        rev = subprocess.check_output([git,"--git-dir="+str(bare),"rev-parse","main"],text=True).strip()
        result = {"ref":"refs/heads/main", "object":{"sha":rev,"type":"commit"}}
    else: sys.exit("Unexpected GitHub command: "+str(args))
    print(json.dumps(result))
elif tool == "swift":
    if not any(x.endswith("Install.swift") for x in args): sys.exit("Unexpected build")
    event("install")
    dst = root/"home/Applications/PokerLab.app"
    shutil.copytree("dist/PokerLab.app",dst,dirs_exist_ok=True)
elif tool == "open":
    event("open")
elif tool == "package.sh":
    event("package")
    app = Path("dist/PokerLab.app/Contents")
    app.mkdir(parents=True,exist_ok=True)
    shutil.copy("Packaging/Info.plist",app)
    shutil.copy("Sources/PokerLab/App.swift",app/"test-build")
else:
    event(tool.split(".")[0])
    if tool == "test.sh":
        if args != ["--no-report"]: sys.exit("Test would rewrite coverage")
        if fault == "change": Path("Sources/PokerLab/App.swift").write_text("// edited during test")
'''


def check(test, message):
    if not test:
        raise AssertionError(message)


def run(root):
    client, remote, tools = root/"client", root/"remote.git", root/"tools"
    scripts = client/"scripts"
    for directory in [scripts, tools, root/"home", client/"Packaging", client/"Sources/PokerLab"]:
        directory.mkdir(parents=True)
    env = dict(HOME=str(root/"home"), PATH=str(tools), TMPDIR=str(root), SIM_ROOT=str(root),
               TARGET_URL=URL, REAL_GIT=shutil.which("git"), GIT_ALLOW_PROTOCOL="file",
               GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull, GIT_TERMINAL_PROMPT="0",
               LANG="en_US.UTF-8", PYTHONUTF8="1")
    for binary in ["bash","sh","dirname","mkdir","cmp","cp","mv","mktemp","date","diff","cat"]:
        (tools/binary).symlink_to(shutil.which(binary))
    (tools/"python3").symlink_to(sys.executable)
    for name in ["build.sh","install.sh","run.sh","update.py"]:
        shutil.copy2(SOURCE/name,scripts/name)
    shutil.copy(SOURCE.parent/".gitignore",client)
    for name in ["git","gh","swift","open","test.sh","check-examples.sh","verify-bundle.sh","package.sh"]:
        path = (scripts if name.endswith(".sh") else tools)/name
        path.write_text(TOOLS)
        path.chmod(0o755)
    info = dict(CFBundleIdentifier="local.pokerlab.desktop",CFBundleExecutable="PokerLab",PokerLabLocalBuild=True)
    (client/"Packaging/Info.plist").write_bytes(plistlib.dumps(info))
    (scripts/"Install.swift").touch()
    source = client/"Sources/PokerLab/App.swift"
    source.write_text("// initial\n")

    def git(*args):
        return subprocess.check_output(["git",*args],cwd=client,env=env,text=True).strip()

    def tip():
        return git("--git-dir="+str(remote),"rev-parse","main")

    def update(*args, script="build.sh", fault="", expect=0):
        trace = root/"trace"
        trace.write_text("")
        result = subprocess.run([str(scripts/script),*args],cwd=client,env=dict(env,FAULT=fault),
                                timeout=40,capture_output=True,text=True)
        entries = trace.read_text().splitlines()
        if expect is not None:
            check(result.returncode in expect if isinstance(expect,tuple) else result.returncode==expect,
                  (fault,result.returncode,entries,result.stdout,result.stderr))
        check("force" not in entries, "force push attempted")
        return entries

    git("init","--bare","-b","main",str(remote))
    git("init","-b","main")
    for k,v in [("user.name","Sync Test"),("user.email","sync@example.invalid")]:
        git("config","--local",k,v)
    git("add",".")
    git("commit","-m","fixture")
    git("remote","add","origin",URL)
    git("push","-u","origin","main")
    first = tip()
    source.write_text("// new version\n")
    check(update()==["package"],"unset local flag must never push")
    git("config","--local","pokerlab.autoSync","true")
    check(update("--package-only")==["package"],"package-only must stay local")
    check(tip()==first,"unexpected publication")
    for name in [".env","PokerLab-学习档案.json","notes.txt","cache.sqlite"]:
        (client/name).write_text("private test fixture")
    events = update(script="install.sh")
    check("test" in events and "install" in events and "push" in events,events)
    check(events.index("test")<events.index("install")<events.index("push"),events)
    synced = tip()
    check(synced!=first and synced==git("rev-parse","HEAD"),"first sync")
    check(not git("diff","--name-only",first,synced,"--",".",":(exclude)Sources/PokerLab/App.swift"),
          "untracked personal data or test artifacts leaked")
    app = root/"home/Applications/PokerLab.app"
    inode = app.stat().st_ino
    update()
    check(tip()==synced==git("rev-parse","HEAD"),"duplicate commit")
    source.write_text("// changed again\n")
    for problem in ["test","check-examples","package","verify-bundle","install","change"]:
        events = update(fault=problem,expect=(1,2))
        check("push" not in events and tip()==synced==git("rev-parse","HEAD"),(problem,events))
        check(source.read_text()=="// edited during test" if problem=="change" else problem in events,events)
        if problem!="install":
            check("install" not in events,(problem,events))
    events = update(fault="commit",expect=3)
    check("push" not in events and tip()==synced and not git("diff","--cached","--name-only"),
          "failed commit left staging behind")
    for problem in ["public","different-id","account","offline","push"]:
        events = update(script="run.sh",fault=problem,expect=3)
        check(tip()==synced and "open" in events,(problem,events))
        check(("push" in events)==(problem=="push"),(problem,events))
    pending = git("rev-parse","HEAD")
    update()
    check(tip()!=synced and tip()==pending==git("rev-parse","HEAD"),"retry with original commit")
    check(app.stat().st_ino==inode,"application root changed")
    check((app/"Contents/test-build").read_text()==source.read_text(),"stale application")
    extra = client/"Sources/PokerLab/New.swift"
    extra.write_text("// another file")
    git("switch","-q","-c","topic")
    check("push" not in update(expect=3) and tip()==pending,"pushed from topic")
    git("switch","-q","main")
    git("config","remote.origin.pushurl",URL+".other")
    check("push" not in update(expect=3) and tip()==pending,"pushed to unknown address")
    git("config","--unset","remote.origin.pushurl")
    extra.write_text("let token = \"ghp_" + "0"*32 + "\"")
    check("push" not in update(expect=3) and tip()==pending,"secret check bypassed")
    extra.write_text("// new source")
    update()
    check(git("show",tip()+":Sources/PokerLab/New.swift")==extra.read_text(),"new source omitted")
    (client/"local.txt").write_text("manual")
    git("add","local.txt")
    index = git("write-tree")
    source.write_text("// change with manual staging\n")
    check("push" not in update(expect=3),"pushed staged user data")
    check(git("write-tree")==index and source.read_text().startswith("// change"),"staged files altered")
    check("local.txt" not in git("ls-tree","-r","--name-only",tip()),"manual staging leaked")
    git("restore","--staged","local.txt")
    peer = git("commit-tree","HEAD^{tree}","-p",tip(),"-m","peer")
    git("push","-q","origin",peer+":refs/heads/main")
    check("push" not in update(expect=3) and tip()==peer,"remote divergence was overwritten")
    print("Offline update checks passed")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="pokerlab-update-") as folder:
        run(Path(folder).resolve())

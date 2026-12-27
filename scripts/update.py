#!/usr/bin/env python3
"""Test and deploy PokerLab, then fast-forward its private GitHub branch."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
REPO = "GAKK1SMILE/PokerLab"
URL = "https://github.com/" + REPO + ".git"
REPO_ID = 1514058956
ACCOUNT_ID = 230005113
BRANCH = "refs/heads/main"
API = "repos/" + REPO
FIXED = {".gitignore", "Package.swift", "Package.resolved", "README.md", "AGENTS.md",
         "PokerLab-Codex.md", "PokerLab-Levels.json", "PokerLab-Preview.html",
         "verify.cjs", "dist/.gitkeep", "Packaging/Info.plist", "Packaging/PokerLab.icns",
         "PokerLab.xcodeproj/project.pbxproj"}
SOURCE = re.compile(
    r"(?:Sources|Tests)/.+\.swift|Sources/Content/Guides/[A-Z]\d+\.json|"
    r"scripts/[^/]+\.(?:swift|py|sh)|docs/[^/]+\.md|docs/images/[^/]+\.(?:png|gif)|"
    r"docs/examples/(?:level|range)\.json|PokerLab\.xcodeproj/xcshareddata/xcschemes/[^/]+\.xcscheme"
)
SECRET = re.compile(
    rb"-----BEGIN (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----|"
    rb"gh[pousr]_[A-Za-z0-9]{24,}|github_pat_[A-Za-z0-9_]{24,}|"
    rb"(?:sk-(?:proj-)?|AKIA|ASIA)[A-Za-z0-9_-]{16,}|"
    rb"(?:api_?key|client_?secret|password|access_?token)\s*[:=]\s*[\x22\x27][^\s\x22\x27]{8,}|"
    rb"https?://[^\s/:]+:[^@\s/]+@", re.I
)


class Blocked(Exception):
    """The tested app can run locally, but these changes must not be pushed."""


def command(*args, output=False, env=None, timeout=None):
    return subprocess.run(args, cwd=ROOT, env=env, check=True, timeout=timeout,
                          stdout=subprocess.PIPE if output else None).stdout


def git(*args, env=None):
    return command("git", *args, output=True, env=env).decode().rstrip("\n")


def api(endpoint):
    return json.loads(command("gh", "api", "--hostname", "github.com", endpoint,
                              output=True, timeout=20))


def check_target():
    if git("symbolic-ref", "-q", "HEAD") != BRANCH:
        raise Blocked("只自动同步 main 分支")
    if any(git("remote", "get-url", *opts, "--all", "origin") != URL for opts in [(), ("--push",)]):
        raise Blocked("origin 的拉取或推送地址与指定私有仓库不一致")
    if git("rev-parse", "--show-toplevel") != str(ROOT):
        raise Blocked("工作区与 Git 仓库根目录不一致")
    for marker in ["MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "rebase-apply", "rebase-merge"]:
        if (ROOT / git("rev-parse", "--git-path", marker)).exists():
            raise Blocked("有未结束的 Git 操作")


def allowed(name):
    return name in FIXED or (SOURCE.fullmatch(name) and not any(
        p.startswith(".") or p in ("Backups", "xcuserdata") for p in Path(name).parts))


def check_delta(old, new):
    """Inspect all newly reachable files, including intermediate local commits."""
    changes = git("diff-tree", "-r", "--raw", "--no-abbrev", "--no-renames", "-z", old, new)
    entries = changes.rstrip("\0").split("\0") if changes else []
    for header, name in zip(entries[::2], entries[1::2]):
        _, mode, _, oid, status = header.split()
        if not allowed(name):
            raise Blocked(f"提交包含非项目路径，请检查 {name}")
        if status == "D":
            continue
        if mode not in ("100644", "100755"):
            raise Blocked(f"不能自动发布链接或子模块 {name}")
        if SECRET.search(command("git", "cat-file", "blob", oid, output=True)):
            raise Blocked(f"疑似凭据，请检查 {name}")


def snapshot(head, index):
    """Make a candidate tree without staging or overwriting the user's edits."""
    if git("diff", "--cached", "--name-only", "-z"):
        raise Blocked("暂存区已有手动更改，已保留原状")
    files = git("ls-files", "-z", "--modified", "--others", "--exclude-standard")
    paths = sorted({name for name in files.split("\0") if name and allowed(name)})
    env = dict(os.environ, GIT_INDEX_FILE=str(index))
    git("read-tree", head, env=env)
    if paths:
        git("--literal-pathspecs", "add", "-A", "--", *paths, env=env)
    tree = git("write-tree", env=env)
    check_delta(head, tree)
    return tree, paths


def publish(head, tree, paths):
    check_target()
    if git("rev-parse", "HEAD") != head or git("diff", "--cached", "--name-only", "-z"):
        raise Blocked("更新期间分支或暂存区发生变化")
    if tree != git("rev-parse", "HEAD^{tree}"):
        git("--literal-pathspecs", "add", "-A", "--", *paths)
        if git("write-tree") != tree:
            raise Blocked("待提交文件已发生变化，请检查暂存区")
        try:
            command("git", "commit", "--quiet", "-m", "Update PokerLab after passing release checks")
        except (OSError, subprocess.SubprocessError):
            # Only undo our own staging if neither HEAD nor the candidate
            # index has changed. Never touch the working files.
            if git("rev-parse", "HEAD") == head and git("write-tree") == tree:
                git("--literal-pathspecs", "restore", "--staged", "--", *paths)
            raise
        head = git("rev-parse", "HEAD")
        print("已保存本地提交", head[:10], flush=True)
    if git("rev-parse", "HEAD^{tree}") != tree:
        raise Blocked("本地提交与通过测试的内容不一致")
    user = api("user")
    if user.get("id") != ACCOUNT_ID or user.get("login") != REPO.split("/")[0]:
        raise Blocked("当前 GitHub 账号不匹配")
    info = api(API)
    if not (info.get("id") == REPO_ID and info.get("full_name") == REPO
            and info.get("private") is True and info.get("visibility") == "private"
            and info.get("default_branch") == "main" and info.get("permissions", {}).get("push")
            and not info.get("archived")):
        raise Blocked("仓库身份、私有状态、默认分支或写入权限未通过核验")
    ref = API + "/git/ref/heads/main"
    remote = api(ref)["object"]["sha"]
    if remote == head:
        print("远端已是当前版本", head[:10])
        return
    if not re.fullmatch("[0-9a-f]{40}", remote):
        raise Blocked("无法确认 GitHub 主分支")
    if subprocess.run(["git", "merge-base", "--is-ancestor", remote, head],
                      cwd=ROOT, stderr=subprocess.DEVNULL).returncode:
        raise Blocked("远端有未合并的提交，请先检查分支差异")
    for line in git("rev-list", "--parents", remote+".."+head).splitlines():
        commit, *parents = line.split()
        if len(parents) != 1:
            raise Blocked("有待人工核对的合并提交")
        check_delta(parents[0], commit)
    check_target()
    if git("rev-parse", "HEAD") != head:
        raise Blocked("推送前本地分支已改变")
    command("git", "-c", "push.followTags=false", "-c", "remote.origin.mirror=false",
            "push", "--recurse-submodules=no", "origin", head+":"+BRANCH, timeout=90)
    if api(ref)["object"]["sha"] != head:
        raise Blocked("推送后远端版本未能与本地提交对应")
    print("已核验私有仓库", REPO, "main", head[:10])


ERRORS = (Blocked, OSError, subprocess.SubprocessError, ValueError, KeyError)


def update(install):
    # Only the explicitly enabled checkout can publish.
    if git("config", "--local", "--bool", "--get", "pokerlab.autoSync") != "true":
        raise Blocked("当前仓库未启用自动同步")
    build = ROOT / ".build"
    build.mkdir(exist_ok=True)
    with (build/"update.lock").open("a") as lock, tempfile.TemporaryDirectory(dir=build) as tmp:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        index = Path(tmp)/"candidate"
        blocked = None
        try:
            check_target()
            head = git("rev-parse", "HEAD")
            tree, paths = snapshot(head, index)
        except ERRORS as exc:
            blocked = exc
        command("./scripts/test.sh", "--no-report")
        command("./scripts/check-examples.sh")
        command("./scripts/package.sh")
        command("./scripts/verify-bundle.sh")
        if not blocked and (git("rev-parse", "HEAD") != head or snapshot(head, index)[0] != tree):
            raise Blocked("测试期间项目发生变化，请重新更新")
        app = Path.home() / "Applications/PokerLab.app"
        if install or app.exists():
            # Strict mode refuses an unrelated same-named app. The outer
            # directory must keep its identity across a Contents exchange.
            before = app.stat() if app.exists() else None
            command("swift", "scripts/Install.swift")
            if before and not os.path.samestat(before, app.stat()):
                raise Blocked("已安装应用的目录标识改变")
            command("diff", "-qr", "dist/PokerLab.app/Contents", str(app / "Contents"))
        try:
            if blocked:
                raise blocked
            publish(head, tree, paths)
        except ERRORS as exc:
            print(f"本地更新已通过，GitHub 同步尚未确认。{exc}", file=sys.stderr)
            print("修复后重跑 ./scripts/build.sh 可继续同步。", file=sys.stderr)
            return 3
    return 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--install", action="store_true")
    os.environ.update(GIT_TERMINAL_PROMPT="0", GH_PROMPT_DISABLED="1")
    try:
        sys.exit(update(parser.parse_args().install))
    except BlockingIOError:
        sys.exit("另一次更新正在进行，请稍后重试。")
    except ERRORS as error:
        sys.exit(f"本次更新未完成，未执行推送。{error}")

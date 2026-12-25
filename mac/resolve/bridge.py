# Runs inside Resolve's own Python. One JSON object per line in, one per line out.
# Only the commands below exist. Nothing sent to it is ever run as code.
# The person's timeline is never edited: every change happens on a new timeline.
import json
import re
import sys

import DaVinciResolveScript as dvr

reply_to = sys.stdout
sys.stdout = sys.stderr  # Anything else printed must not mix with the replies.


class Problem(Exception):
    pass


def check(value, message):
    if not value:
        raise Problem(message)
    return value


def resolve():
    return check(dvr.scriptapp("Resolve"), "Resolve is not reachable.")


def project():
    return check(resolve().GetProjectManager().GetCurrentProject(), "No project is open in Resolve.")


def timeline(p):
    return check(p.GetCurrentTimeline(), "No timeline is open in Resolve.")


def videos(t):
    return t.GetItemListInTrack("video", 1) or []


def names(p):
    return {p.GetTimelineByIndex(i).GetName() for i in range(1, p.GetTimelineCount() + 1)}


def next_name(p, current):
    base = re.sub(r" - Unstuck \d+$", "", current)
    n = 1
    while "%s - Unstuck %d" % (base, n) in names(p):
        n += 1
    return "%s - Unstuck %d" % (base, n)


def size(t):
    return int(t.GetSetting("timelineResolutionWidth")), int(t.GetSetting("timelineResolutionHeight"))


def captions(t):
    return sum(len(t.GetItemListInTrack("subtitle", i) or []) for i in range(1, t.GetTrackCount("subtitle") + 1))


def shape(t, fps, width, height):
    check(t.SetSetting("useCustomSettings", "1"), "Resolve would not change the timeline settings.")
    if fps:
        # Resolve 21.1 takes whole numbers only: "29" gives 29.97, "23" gives 23.976, "24" gives 24.
        wanted = float(str(fps).split()[0])
        t.SetSetting("timelineFrameRate", str(int(wanted)))
        check(abs(float(t.GetSetting("timelineFrameRate")) - wanted) < 0.01, "Resolve would not set the frame rate.")
    for key, value in (("timelineResolutionWidth", width), ("timelineResolutionHeight", height)):
        check(t.SetSetting(key, str(value)), "Resolve would not set the frame size.")


def fill_frame(t):
    """A vertical frame is filled edge to edge, not framed by black bars."""
    check(t.SetSetting("timelineInputResMismatchBehavior", "scaleToCrop"), "Resolve would not fill the frame.")


def copy_of(p, t):
    new = check(t.DuplicateTimeline(next_name(p, t.GetName())), "Resolve would not copy the timeline.")
    check(p.SetCurrentTimeline(new), "Resolve would not open the new timeline.")
    return new


def fill(p, name, parts, fps, width, height, previous):
    """A new timeline holding the parts. If Resolve refuses any step, nothing is left behind."""
    pool = p.GetMediaPool()
    new = check(pool.CreateEmptyTimeline(name), "Resolve would not make a new timeline.")
    try:
        if width:
            shape(new, fps, width, height)
        check(p.SetCurrentTimeline(new), "Resolve would not open the new timeline.")
        if width and int(height) > int(width):
            fill_frame(new)
        added = pool.AppendToTimeline(parts)
        check(added and len(added) == len(parts), "Resolve did not add all the parts to the new timeline.")
    except Exception:
        if previous:
            p.SetCurrentTimeline(previous)
        pool.DeleteTimelines([new])  # Made a moment ago, by us.
        raise
    return new


def reframe(t):
    return sum(1 for item in videos(t) if not item.SmartReframe())


def subtitle(t):
    r = resolve()
    width, height = size(t)
    settings = {r.SUBTITLE_LANGUAGE: r.AUTO_CAPTION_AUTO}
    if height > width:  # A tall frame has room for far fewer letters.
        settings[r.SUBTITLE_CHARS_PER_LINE] = 18
    if r.GetCurrentPage() != "edit":  # It fails on the Deliver page, where an export leaves you.
        r.OpenPage("edit")
    check(t.CreateSubtitlesFromAudio(settings), "Resolve could not make captions.")
    return check(captions(t), "Resolve made no captions.")


def status(args):
    p = project()
    t = p.GetCurrentTimeline()
    out = {"project": p.GetName(), "timeline": None}
    if t:
        width, height = size(t)
        fps = float(t.GetSetting("timelineFrameRate"))
        out["timeline"] = {
            "name": t.GetName(), "seconds": (t.GetEndFrame() - t.GetStartFrame()) / fps,
            "width": width, "height": height, "clips": len(videos(t)), "captions": captions(t),
        }
    return out


def words(args):
    t = timeline(project())
    clips, failed = [], 0
    for index, item in enumerate(videos(t)):
        media = item.GetMediaPoolItem()
        check(media, "This timeline has a title or effect clip on video track 1, which I cannot cut yet.")
        found = media.GetTranscription()
        if not found or not found.get("segments"):
            media.TranscribeAudio()
            found = media.GetTranscription()
        spoken = [[w["start"], w["end"], w["text"]] for s in (found or {}).get("segments", []) for w in s.get("words", [])]
        failed += 0 if spoken else 1
        clips.append({
            "index": index, "fps": float(media.GetClipProperty("FPS")),
            "startTimecode": media.GetClipProperty("Start TC"),
            "sourceStart": int(item.GetSourceStartFrame()), "sourceEnd": int(item.GetSourceEndFrame()),
            "words": spoken,
        })
    check(clips, "There are no video clips on this timeline.")
    other = sum(len(t.GetItemListInTrack(kind, i) or [])
                for kind in ("video", "audio") for i in range(2, t.GetTrackCount(kind) + 1))
    return {"timeline": t.GetName(), "clips": clips, "untranscribed": failed, "otherTracks": other}


def build(args):
    """A new timeline made of the parts to keep."""
    p = project()
    source = timeline(p)
    check(source.GetName() == args["timeline"], "The open timeline changed, so I stopped.")
    items = videos(source)
    media = [item.GetMediaPoolItem() for item in items]
    fps = source.GetSetting("timelineFrameRate")
    width, height = size(source)
    had_captions = captions(source)
    keep = [{"mediaPoolItem": media[k["index"]], "startFrame": k["start"], "endFrame": k["end"]} for k in args["keep"]]
    new = fill(p, next_name(p, source.GetName()), keep, fps, width, height, source)
    if height > width:
        reframe(new)
    if had_captions:
        subtitle(new)
    return {"timeline": new.GetName()}


def vertical(args):
    p = project()
    t = timeline(p)
    check(videos(t), "There are no video clips on this timeline.")
    width, height = size(t)
    check(height <= width, "This timeline is already vertical.")
    new = copy_of(p, t)
    shape(new, None, 1080, 1920)
    fill_frame(new)
    missed = reframe(new)
    if captions(new):  # Made for a wide frame: make them again to fit.
        for index in range(new.GetTrackCount("subtitle"), 0, -1):
            check(new.DeleteTrack("subtitle", index), "Resolve would not redo the captions.")
        subtitle(new)
    return {"timeline": new.GetName(), "notReframed": missed}


def add_captions(args):
    p = project()
    t = timeline(p)
    check(videos(t), "There are no video clips on this timeline.")
    check(not captions(t), "This timeline already has captions.")
    new = copy_of(p, t)
    return {"timeline": new.GetName(), "captions": subtitle(new)}


def import_video(args):
    p = project()
    pool = p.GetMediaPool()
    media = check(pool.ImportMedia([args["path"]]), "Resolve could not import that file.")[0]
    name, n = args["name"], 2
    while name in names(p):
        name, n = "%s %d" % (args["name"], n), n + 1
    found = re.match(r"(\d+)x(\d+)", media.GetClipProperty("Resolution") or "")
    width, height = found.groups() if found else (None, None)
    fill(p, name, [media], media.GetClipProperty("FPS"), width, height, p.GetCurrentTimeline())
    return {"timeline": name}


def export(args):
    p = project()
    t = timeline(p)
    check(videos(t), "There are no video clips on this timeline.")
    width, height = size(t)
    check(p.SetCurrentRenderFormatAndCodec("mp4", "H264"), "Resolve would not choose MP4.")
    settings = {
        "SelectAllFrames": True, "TargetDir": args["folder"], "CustomName": args["name"],
        "FormatWidth": width, "FormatHeight": height,
    }
    if captions(t):
        settings.update({"ExportSubtitle": True, "SubtitleFormat": "BurnIn"})
    check(p.SetRenderSettings(settings), "Resolve would not accept the export settings.")
    job = check(p.AddRenderJob(), "Resolve would not add the export.")
    check(p.StartRendering([job], False), "Resolve would not start the export.")
    return {"job": job}


def render_status(args):
    found = project().GetRenderJobStatus(args["job"]) or {}
    return {"status": found.get("JobStatus", ""), "percent": found.get("CompletionPercentage", 0),
            "error": found.get("Error", "")}


def stop_render(args):
    project().StopRendering()
    return {}


COMMANDS = {
    "status": status, "words": words, "build": build, "vertical": vertical, "captions": add_captions,
    "import": import_video, "export": export, "render_status": render_status, "stop_render": stop_render,
}


def main():
    for line in sys.stdin:
        try:
            request = json.loads(line)
            command = check(COMMANDS.get(request.get("cmd")), "Unknown command.")
            answer = {"ok": True, "result": command(request.get("args") or {})}
        except Problem as problem:
            answer = {"ok": False, "error": str(problem)}
        except Exception as error:  # A plain report beats a dead bridge.
            print(repr(error), file=sys.stderr)
            answer = {"ok": False, "error": "Resolve did not do that."}
        reply_to.write(json.dumps(answer) + "\n")
        reply_to.flush()


if __name__ == "__main__":
    main()

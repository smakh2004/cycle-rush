# writes database.rules.json: who may take, change and leave a seat, and whose bikes one may speak for
import json
S = ["s%d" % k for k in range(5)]
# nobody there, a race long over, or a room forgotten
old = "(!data.child('slots').exists() || (data.child('at').val() > 0 && data.child('at').val() < now - 420000) || data.child('made').val() < now - 7200000)"
mine = "(" + " || ".join("newData.child('slots/%s/uid').val() === auth.uid" % s for s in S) + ")"
inside = "(" + " || ".join("root.child('rooms/'+$n+'/slots/%s/uid').val() === auth.uid" % s for s in S) + ")"
seat = "$s.matches(/^s[0-4]$/)"
num = lambda a, b: {".validate": "newData.isNumber() && newData.val() >= %d && newData.val() <= %d" % (a, b)}
road = lambda a, b: {".write": "auth != null && %s && data.parent().child('at').val() === 0" % inside, **num(a, b)}
rules = {"rules": {
    ".read": False, ".write": False,
    "rooms": {
        ".read": "auth != null",
        "$n": {
            ".write": "auth != null && $n.matches(/^r[1-9][0-9]{0,2}$/) && newData.exists() && newData.child('at').val() === 0 && newData.child('made').exists() && %s && %s" % (mine, old),
            "race": {".write": "auth != null && %s && data.parent().child('at').val() > 0 && data.parent().child('at').val() < now - 15000" % inside,
                     ".validate": "newData.isString() && newData.val().length < 30"},
            # 0 to a few seconds from now starts a race; back to 0 once it has been on the road for a while
            "at": {".write": "auth != null && %s && ((data.val() === 0 && newData.val() > now && newData.val() < now + 30000) || (data.val() > 0 && data.val() < now - 15000 && newData.val() === 0))" % inside,
                   ".validate": "newData.isNumber()"},
            "made": {".write": "auth != null && %s" % inside, ".validate": "newData.isNumber() && newData.val() < now + 60000"},
            "place": road(0, 4), "spot": road(-1, 2), "sky": road(0, 2), "bots": road(0, 1),
            "slots": {"$s": {
                ".write": "auth != null && %s && data.parent().parent().child('race').exists() && (!data.exists() || data.child('uid').val() === auth.uid) && (!newData.exists() || newData.child('uid').val() === auth.uid)" % seat,
                ".validate": seat + " && newData.hasChildren(['uid','name','rider','bike','since','on'])",
                "uid": {".validate": "newData.isString() && newData.val().length < 64"},
                "name": {".validate": "newData.isString() && newData.val().matches(/^[A-Z0-9 _-]{1,12}$/)"},
                "rider": num(0, 4), "bike": num(0, 5),
                "since": {".validate": "newData.isNumber() && newData.val() < now + 60000"},
                "on": {".validate": "newData.isString() && newData.val().length < 30"},
                "$other": {".validate": False}}},
            "$other": {".validate": False}}},
    "live": {"$n": {
        ".read": "auth != null",
        "$s": {
            ".write": "auth != null && %s && %s && (root.child('rooms/'+$n+'/slots/'+$s+'/uid').val() === auth.uid || !root.child('rooms/'+$n+'/slots/'+$s).exists() || root.child('rooms/'+$n+'/slots/'+$s+'/on').val() === '')" % (seat, inside),
            ".validate": "newData.isString() && newData.val().length < 320"}}}}}
json.dump(rules, open("database.rules.json", "w"), indent=1)

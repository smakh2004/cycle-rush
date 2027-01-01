# writes database.rules.json: who may take, change and leave a seat, and whose bikes one may speak for
import json
S = ["s%d" % k for k in range(5)]
old = "(!data.child('slots').exists() || data.child('at').val() < now - 420000)"            # nobody there, or a race long over
keep = " && ".join("(!data.child('slots/%s').exists() || newData.child('slots/%s/uid').val() === data.child('slots/%s/uid').val())" % (s, s, s) for s in S)
mine = "(" + " || ".join("newData.child('slots/%s/uid').val() === auth.uid" % s for s in S) + ")"
same = "newData.child('race').val() === data.child('race').val() && newData.child('at').val() <= data.child('at').val()"
inside = "(" + " || ".join("root.child('rooms/'+$n+'/slots/%s/uid').val() === auth.uid" % s for s in S) + ")"
seat = "$s.matches(/^s[0-4]$/)"
num = lambda a, b: {".validate": "newData.isNumber() && newData.val() >= %d && newData.val() <= %d" % (a, b)}
rules = {"rules": {
    ".read": False, ".write": False,
    "rooms": {
        ".read": "auth != null",
        "$n": {
            ".write": "auth != null && $n.matches(/^r[1-9][0-9]{0,2}$/) && newData.exists() && %s && (%s || (%s && %s))" % (mine, old, keep, same),
            "race": {".validate": "newData.isString() && newData.val().length < 30"},
            "at": {".write": "auth != null && %s && newData.exists() && newData.val() < data.val() && newData.val() > now" % inside,
                   ".validate": "newData.isNumber() && newData.val() < now + 60000"},
            "place": num(0, 4), "spot": num(-1, 2), "sky": num(0, 2),
            "slots": {"$s": {
                ".write": "auth != null && %s && data.parent().parent().child('race').exists() && (!data.exists() || data.child('uid').val() === auth.uid) && (!newData.exists() || newData.child('uid').val() === auth.uid)" % seat,
                ".validate": seat + " && newData.hasChildren(['uid','name','rider','bike'])",
                "uid": {".validate": "newData.isString() && newData.val().length < 64"},
                "name": {".validate": "newData.isString() && newData.val().matches(/^[A-Z0-9 _-]{1,12}$/)"},
                "rider": num(0, 4), "bike": num(0, 5),
                "$other": {".validate": False}}},
            "$other": {".validate": False}}},
    "live": {"$n": {
        ".read": "auth != null",
        "$s": {
            ".write": "auth != null && %s && %s && (root.child('rooms/'+$n+'/slots/'+$s+'/uid').val() === auth.uid || !root.child('rooms/'+$n+'/slots/'+$s).exists())" % (seat, inside),
            ".validate": "newData.isString() && newData.val().length < 320"}}}}}
json.dump(rules, open("database.rules.json", "w"), indent=1)

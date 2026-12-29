#!/usr/bin/env python3
"""Writes the synthetic HiWire project used by the tests. No real lyrics."""
import pathlib, plistlib, sqlite3, uuid

def archived(text, attributed):
    uid = plistlib.UID
    objects = ["$null"]
    if attributed:
        objects += [{"NSString": uid(2), "NSAttributes": uid(3), "$class": uid(4)},
                    {"NS.string": text, "$class": uid(4)}, {"$class": uid(4)},
                    {"$classname": "NSObject", "$classes": ["NSObject"]}]
    else:
        objects += [text]
    return plistlib.dumps({"$version": 100000, "$archiver": "NSKeyedArchiver",
                           "$top": {"root": uid(1)}, "$objects": objects}, fmt=plistlib.FMT_BINARY)

path = pathlib.Path(__file__).parent.parent / "Tests/GordoCoreTests/Fixtures/synthetic-hiwire.sqlite"
path.unlink(missing_ok=True)
db = sqlite3.connect(path)
db.execute("CREATE TABLE ZSONG (Z_PK INTEGER PRIMARY KEY, ZNAME VARCHAR, ZUUID VARCHAR, ZTEXT BLOB, ZTIMELINE BLOB)")
songs = [
    ("A  CON TIEMPOS ", "11111111-1111-1111-1111-111111111111",
     "título\n\nprimera línea ñ\nsigue sin tiempo\n\nsegunda\n3:00 en punto\n\nfinal",
     "0,9,1200.6000000238419;2,5,1209.0;5,5,1213.3333333432674;7,1,1216.0"),
    ("B SIN TIEMPOS", "22222222-2222-2222-2222-222222222222", "uno\ndos\ntres\n\ncuatro", "0,0,0.0"),
    ("C VACIA", "33333333-3333-3333-3333-333333333333", "", None),
    ("E SOLO MARCAS", "55555555-5555-5555-5555-555555555555", None, "1,5,2104.0"),
    ("F INICIO CERO", "66666666-6666-6666-6666-666666666666", "Escena", "0,5,0"),
    ("G ORDEN", "77777777-7777-7777-7777-777777777777", "Uno\nDos\nTres", "0,5,200;1,5,199;2,5,202"),
    ("H SIN UUID", None, "Versión uno", None),
    ("H SIN UUID", None, "Versión dos", None),
]
for name, identifier, text, timeline in songs:
    db.execute("INSERT INTO ZSONG (ZNAME, ZUUID, ZTEXT, ZTIMELINE) VALUES (?,?,?,?)",
               (name, identifier, (archived(text, True) if text is not None else None), timeline and archived(timeline, False)))
db.execute("INSERT INTO ZSONG (ZNAME, ZUUID, ZTEXT) VALUES ('D DAÑADA', 'x', ?)", (b"no es un plist",))
db.commit()
db.close()

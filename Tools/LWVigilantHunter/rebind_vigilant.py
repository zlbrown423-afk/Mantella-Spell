"""Makes the new Frostfruit Inn Vigilant (LWVigilantHunter.esp ref xx000802) the same person as the lost one.

    python -I rebind_vigilant.py <World.sqlite> <conversations folder> [--dry-run]

* Living World: one npc_ref_alias row, so the new reference resolves to the old npc_id (218 in ZacharyLex1):
  memories, feelings, known names and facts all carry over (same mechanism as livingworld/store/rebind.py).
* Mantella: copies <world>/Vigilant Vampire Hunter - 001655 to <world>/Vigilant Vampire Hunter - 000802
  (summaries + transcript) unless that folder already exists. Nothing is moved or deleted.
Run with Mantella and the game closed, after `livingworld.memory.plant` (so the copied summary has the new paragraph).
"""
import shutil, sqlite3, sys
from pathlib import Path

WORLD = 'ZacharyLex1'
NAME = 'Vigilant Vampire Hunter'
OLD_REF = 'load_index:FF|0x00001655'
NEW_BASE = ('LWVigilantHunter.esp', '0x00000801')
NEW_REF = 'LWVigilantHunter.esp|0x00000802'


def main(db_path, conversations, dry=False):
    db = sqlite3.connect(db_path)
    row = db.execute("SELECT npc_id, created_gt FROM npc WHERE display_name = ? AND ref_form_id = ?", (NAME, OLD_REF)).fetchone()
    if not row:
        raise SystemExit(f'no {NAME} with ref {OLD_REF} in {db_path}')
    npc_id = row[0]
    clash = db.execute("SELECT npc_id FROM npc WHERE plugin = ? AND base_form_id = ? AND ref_form_id = ?", (*NEW_BASE, NEW_REF)).fetchone()
    gt = db.execute("SELECT MAX(game_time) FROM world_event").fetchone()[0] or row[1]
    print(f'{NAME}: npc_id {npc_id}; new reference already met as a stranger: {clash[0] if clash else "no"}')
    if not dry:
        with db:
            if clash and clash[0] != npc_id:
                db.execute("UPDATE npc SET ref_form_id = ref_form_id || '|replaced' WHERE npc_id = ?", (clash[0],))
            db.execute("INSERT OR REPLACE INTO npc_ref_alias (plugin, base_form_id, ref_form_id, npc_id, created_gt)"
                       " VALUES (?,?,?,?,?)", (*NEW_BASE, NEW_REF, npc_id, gt))
            # the summary's save-timeline notes (memory/summary_timeline.py) follow the copied folder
            old_f, new_f = f'{WORLD}/{NAME} - 001655', f'{WORLD}/{NAME} - 000802'
            for table, cols in (('summary_line', 'timeline_id, folder, line_hash, game_time'),
                                ('summary_file', 'timeline_id, folder, file_number, game_time')):
                if not db.execute(f"SELECT 1 FROM {table} WHERE folder = ?", (new_f,)).fetchone():
                    sel = cols.replace('folder', '?')
                    n = db.execute(f"INSERT INTO {table} ({cols}) SELECT {sel} FROM {table} WHERE folder = ?",
                                   (new_f, old_f)).rowcount
                    print(f'{table}: {n} rows copied to the new folder')
        db.execute('PRAGMA wal_checkpoint(TRUNCATE)')
    print('alias rows:', db.execute('SELECT * FROM npc_ref_alias WHERE npc_id = ?', (npc_id,)).fetchall())
    db.close()
    base = Path(conversations) / WORLD
    src, dst = base / f'{NAME} - 001655', base / f'{NAME} - 000802'
    if not src.is_dir():
        raise SystemExit(f'missing {src}')
    if dst.exists():
        print('Mantella folder already there:', dst)
    elif not dry:
        shutil.copytree(src, dst)
        print('copied', src, '->', dst)
    else:
        print('would copy', src, '->', dst)


if __name__ == '__main__':
    a = [x for x in sys.argv[1:] if x != '--dry-run']
    main(a[0], a[1], '--dry-run' in sys.argv)

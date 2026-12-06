# LWStewardLedger

A small companion plugin for the Living World build of Mantella: the game side of the **Steward's Desk**, where
the player serves as Clerk of the Court in Dragonsreach (MantellaExtension `livingworld/governance`, milestone G2).

* When you accept the post (tell Proventus "I accept the post", then say yes), he hands you the **Court Ledger**
  and you learn the lesser power **Court Business**.
* Open the ledger and close it again: the court's pages follow as message boxes (treasury, petitions waiting,
  your standing, the latest reports, news from court). The power shows a menu of the same sections, so you can
  read one without the book (handy in VR).
* While petitions wait for you, the journal quest **The Steward's Desk** shows the objective *"Petitions are
  waiting at the steward's desk (Court Ledger)"*; it is ticked off once none are waiting.
* Nothing here changes the court's records. The server decides everything: you decide petitions by talking to
  Proventus or the Jarl, and confirm with a spoken yes.
* If the book is lost, it is not handed over again; the power is kept while you hold the post.
* No answer from the server within about 12 seconds says "The ledger's ink is still wet" instead of nothing.
* `MANTELLA_LW_GOVERNANCE=1` on the server switches the court on (off by default: the pages are blank).

How it fits together: at each conversation start the server sends `mantella_lw_gov_post` (your post and the
petitions waiting); `MantellaConversation` passes it on as the mod event `LivingWorld_GovPost`, with the world id
and port. When you accept the post the server sends `mantella_lw_gov_give_ledger` with the steward's line,
passed on as `LivingWorld_GovLedgerGiven`. Opening the book (`LWStewardLedger_Book.OnRead`) or the power
(`LWStewardLedger_Effect`) sends `LivingWorld_GovLedgerOpen`; `LWStewardLedger_Quest` then sends the request
`mantella_lw_gov_ledger` straight to the server and reads the reply (`mantella_lw_gov_ledger_pages`) straight
from SKSE_HTTP, so it works outside conversations. Master: Skyrim.esm only.

Records (ESL-sized, form IDs from 0x800): quest `LWStewardLedger_Quest` (start-game enabled), book
`LWStewardLedger_Book`, magic effect `LWStewardLedger_Effect`, lesser power `LWStewardLedger_Power`, message
`LWStewardLedger_Menu` (Treasury / Petitions / Standing / Reports / News / Close), journal quest
`LWStewardLedger_Desk`.

Build on the play PC: `powershell -ExecutionPolicy Bypass -File build.ps1`. It takes the journal look from
`..\LWDiary\vanilla.json` (or makes it with `..\LWDiary\find_vanilla.py`), then Spriggit + Papyrus Compiler as for
LWDiary. The zip lands in `Dist\` for Vortex. It needs the Mantella-Spell build with `LivingWorldGovPost` in
`MantellaConversation`.

Console: `help "Court Ledger" 4`, `player.additem <prefix>000801 1`, `player.addspell <prefix>000803`.

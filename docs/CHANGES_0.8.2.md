# KosaEdit 0.8.2 (15)

14 października 2026 / 14 October 2026

## Polski

**Listy nazw ujęć w projekcie:** przygotuj kilka list dla jednej kamery albo przypisz listę jednej, wielu lub wszystkim kamerom. Otwórz **Timeline > Manage shot name lists…**, **Settings > Project** albo ikonę przy **Shot title**. Manager ma dodawanie, wklejanie nazw po jednej w wierszu, kolejność, usuwanie i zakres kamer. **Save lists** zatwierdza jeden krok Undo; Cancel odrzuca szkic.

**Szybki wybór i ręczny tekst:** Add/Edit shot oraz Inspector mają menu list obok pola tytułu. Cue list udostępnia prawym przyciskiem **Assign title** z grupami list i **Edit title…** z edytowalnym polem rozwijanym. Enter/Save zatwierdza, Escape/Cancel anuluje. Nazwa jest kopiowana do ujęcia; zmiana albo usunięcie listy nie zmienia gotowych tytułów. Zmiany nazw i Undo/Redo zachowują zaznaczenie, utwór, timecode i wyjścia, bez ponownego wczytania wideo. Zwykła blokada edycji przy ARM oraz zabezpieczenia nieaktualnego projektu/ujęcia nadal obowiązują.

Katalog zapisuje się z `.kosaedit` i odzyskiwaniem. Starsze projekty bez katalogu otwierają się z pustymi listami. Lista globalna obejmuje również kamery dodane później; lista bez przypisanych kamer pozostaje zapisana i ukryta w ich menu. Usunięcie kamery usuwa jej przypisania, bez przenoszenia na kamerę zastępczą. Zapis normalizuje odstępy oraz usuwa puste i powtórzone wpisy, zachowując kolejność i wielkość liter. Limity: **128 list**, **512 tytułów na listę**, **80 znaków nazwy listy**, **256 znaków tytułu katalogowego**. CSV/EDL nie przenosi katalogu.

To wydanie zawiera także wszystkie poprawki 0.8.1:

- **Zoom + / = / - i Fit timeline** pokazują cały wybrany utwór lub całą setlistę. Suwak logarytmiczny obsługuje długie realizacje. Mała skala rysuje zwięzły kolorowy przegląd z osobnym zaznaczeniem i aktywnością; edycja krawędzi wymaga przybliżenia. Zmiana zoomu działa przy ARM/LTC/REC bez zmiany transportu.
- **Długie ujęcia:** domyślna długość do **24 h** i przycisk **Set duration to song end**. Granice utworu, doby TC i kolizje pozostają sprawdzane.
- **Ciągły odsłuch referencyjny:** sam drift nie wywołuje już cyklicznych seek co dwie sekundy. Łagodna korekta tempa, jednorazowe przygotowanie audio i naturalny powrót po buforowaniu ograniczają przerwy. **Reference offset** oraz jawny **Resync reference** wyrównują sam podgląd bez zmiany zegara i miksera. Wstecz i szybki podgląd bez obsługi kodeka są nadal wyciszone.

Companion pozostaje **0.2.0**, **API 0.5 / Feedback 1**. Podręczniki PL/EN opisują aktualny zakres; odbiór odsłuchu, fizycznego ATEM/LTC i sprzętu capture wymaga osobnych prób.

## English

**Project shot name lists:** create several lists for one camera, or share a list with one, several or all cameras. Open **Timeline > Manage shot name lists…**, **Settings > Project**, or the icon beside **Shot title**. The manager supports adding, pasting one title per line, ordering, deletion and camera assignment. **Save lists** commits one Undo step; Cancel discards the draft.

**Quick selection and manual text:** Add/Edit shot and Inspector provide a list menu beside the title field. In Cue list, right-click for **Assign title** grouped by list, or **Edit title…** with an editable dropdown. Enter/Save commits; Escape/Cancel discards. A choice copies text into the shot; later list changes or deletion do not change existing titles. Naming changes and Undo/Redo retain selection, song, timecode and outputs without reloading reference video. Armed editing locks and stale project/shot guards still apply.

The catalog is retained in `.kosaedit` and recovery. Older projects without a catalog open with empty lists. Global lists include cameras added later; unassigned lists remain saved but hidden from camera menus. Removing a camera clears its assignments without transferring them to a replacement. Saving normalizes whitespace and removes blank or repeated entries, preserving order and case. Limits: **128 lists**, **512 titles per list**, **80 characters per list name**, **256 per catalog title**. CSV/EDL does not transfer the catalog.

This release also includes all 0.8.1 improvements:

- **Zoom + / = / - and Fit timeline** show the whole selected song or setlist. The logarithmic slider supports long productions. Low zoom uses a compact colored overview with separate selection/activity; zoom in to drag edges. Zoom works during ARM/LTC/REC without changing transport.
- **Long shots:** defaults up to **24 h** and **Set duration to song end**. Song/TC-day bounds and collision checks remain.
- **Continuous reference listening:** drift alone no longer triggers recurring seeks every two seconds. Gentle rate correction, audio preparation once per item and natural recovery after buffering reduce interruptions. **Reference offset** and explicit **Resync reference** align preview without changing the show clock or switcher. Reverse and unsupported native fast preview remain muted.

Companion remains **0.2.0**, **API 0.5 / Feedback 1**. PL/EN manuals cover the current behavior; audible playback and physical ATEM/LTC/capture acceptance require separate testing.

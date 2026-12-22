# KosaEdit 0.9.7 (29) — płynność / responsiveness

Porównanie z 0.9.7 (28). 16 października 2026.

## Polski

- Zmiany tally i aktywnego ujęcia nie przebudowują już narzędzi i struktury hosta timeline, gdy ich dane i uprawnienia pozostają niezmienione. Zegar i oznaczenia aktywnych ujęć nadal odświeżają się lokalnie. Zmiany ARM, blokady, Follow, języka i ustawień pozostają widoczne.
- Mapy wierszy kamer i pasm powstają w cache renderowania zamiast osobno dla każdego widocznego ujęcia. Kontener przewijania przelicza natywne paski dopiero po zmianie geometrii.
- Częste odpytywanie ATEM pobiera bieżące Program, Preview, AUX, stan przejść i tryb obrazu. Nazwy źródeł, macierze dostępności i opisy makr są odświeżane po zmianach metadanych, połączeniu i jawnym odświeżeniu, a kontrolnie co 5 s (co 1 s, gdy callbacki nie są obsługiwane). Polecenia nadal sprawdzają dostępność źródła przy wykonaniu.
- Indeks pokrycia ujęć ogranicza wyszukiwanie aktywnych ujęć do pasujących utworów zamiast sprawdzania każdego utworu przy publikacji zegara. Uwzględnia także nakładające się i wykraczające poza granice utworu ujęcia.
- Setlista i edytory nazw kamer mają osobne granice aktualizacji. Cięcie na mikserze nie odtwarza całej ich struktury. Zmiana projektu, uprawnień, języka i samych danych nadal je odświeża.
- Ponowne otwarcie tego samego projektu unieważnia lokalny szkic nazwy kamery z poprzedniej sesji dokumentu.
- Kolejki ujęć i markerów operatora tworzą potrzebne wiersze podczas przewijania. Niezmienione karty nie przeliczają tekstu i timecodu przy każdym tally. Zachowano kolejkę wszystkich kamer, aktualne ujęcie i pasek odliczania.
- Powtórzenie identycznej wartości miernika poziomu audio nie wysyła dodatkowego powiadomienia interfejsu.
- Dodano powtarzalne pomiary przed/po i kontrole odświeżania. [Raport](TEST_REPORT_0.9.7_build29.md) rozróżnia pomiary programowe od odbioru sprzętowego. Udane wcześniejsze próby z mikserem są informacją od użytkownika; ta kompilacja wymaga ponownej próby na zestawie realizacyjnym.

Układ funkcji, format projektu, skróty JKL/strzałki, uprawnienia wyjść i zasady LTC pozostają zgodne z instrukcjami 0.9.7. Zachowano poprawkę podglądu dopasowania z kompilacji 28. [Aplikacja mobilna](MOBILE_OPERATOR_APP.md) jest propozycją dalszego etapu.

## English

- Tally and active-shot changes no longer rebuild the timeline toolbar and hosting structure when their presentation data and permissions are unchanged. Clock drawing and shot activity remain local. ARM, protection, Follow, language and setting changes still refresh the relevant controls.
- Camera/lane row mappings are prepared in the render cache rather than recomputed by each visible shot. Native scrollers are tiled when geometry changes.
- Frequent ATEM polling reads current Program, Preview, AUX, transition state and video mode. Source names, availability matrices and macro descriptions refresh on metadata changes, connection and explicit refresh, with a 5 s safety refresh (1 s without supported callbacks). Command execution still validates current source availability.
- A song coverage index narrows active-shot publication to candidate songs instead of scanning the entire setlist, including overlapping shots and shots extending beyond song boundaries.
- Separate presentation boundaries keep unchanged setlist and camera-name editor trees stable during live cuts. Project, permission, language and data changes still invalidate them.
- Reopening the same project invalidates a camera-name draft belonging to the previous document session.
- Operator cue/marker lists materialize rows as needed while scrolling. Unchanged cards avoid repeated text/timecode work on tally changes. The all-camera queue, active-shot display and countdown progress remain available.
- Assigning an identical audio-meter level does not emit another UI notification.
- Added repeatable before/after performance fixtures and invalidation regressions. The [test report](TEST_REPORT_0.9.7_build29.md) distinguishes software measurements from physical acceptance. Earlier successful mixer tests were reported by the user; this build needs a new rehearsal on the production rig.

Feature layout, project format, JKL/arrow shortcuts, output permissions and LTC behavior remain compatible with the 0.9.7 manuals. The build 28 matching-preview crash fix is retained. The [mobile operator client](MOBILE_OPERATOR_APP.md) is a proposed next stage, not an implemented feature.

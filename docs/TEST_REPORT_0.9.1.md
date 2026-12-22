# KosaEdit 0.9.1 (20) — testy i wydanie

14 października 2026 / 14 October 2026. Zakres zmian: Q/W przy przypisanym reference video oraz mały edytor ujęcia otwierany dwuklikiem na timeline.

## Wynik

**1760 niezależnych kontroli programowych zaliczonych; zero błędów w końcowych przebiegach.** Core obejmuje 302 testy w 37 suite. Pozostałe zestawy korzystają z prawdziwego AppStore, widoków SwiftUI/AppKit i prywatnych adapterów sprzętu. Z sumy 1789 odjęto 29 identycznych kontroli `runTimelineEditCommandInterfaceRegression`, występujących zarówno w ogólnym UI, jak i zestawie natywnej myszy. Dwa powtarzające się tytuły kontroli palet w ogólnym UI dotyczą osobnych języków PL i EN; są odrębnymi przypadkami. Nie doliczono poprzednich wydań, prób diagnostycznych, trzech opcjonalnych SKIP, benchmarków ani kontroli PDF/pakietu.

| Zestaw | Zaliczono | Dowód |
| --- | ---: | --- |
| Core | 302 | [log](qa/2026-10-14-v0.9.1/core.log) |
| AppStore | 196 | [log](qa/2026-10-14-v0.9.1/appstore.log) |
| Timeline render cache | 65 | [log](qa/2026-10-14-v0.9.1/timeline-render-cache.log) |
| Timeline host | 54 | [log](qa/2026-10-14-v0.9.1/timeline-host.log) |
| Timeline keyboard | 144 | [log](qa/2026-10-14-v0.9.1/timeline-keyboard.log) |
| Workspace host | 343 | [log](qa/2026-10-14-v0.9.1/workspace-host.log) |
| Ogólny interfejs | 369 | [log](qa/2026-10-14-v0.9.1/user-interface-final.log) |
| Natywna mysz i mały edytor | 316 | [log](qa/2026-10-14-v0.9.1/timeline/mouse-quick-release-final.log) |

[Maszynowy raport i deduplikacja](qa/2026-10-14-v0.9.1/regression-summary.json). Natywne 316 kontroli obejmuje 222 myszy, 10 gęstego przeglądu, 55 małego edytora oraz 29 skrótów. Końcowy harness kompilowano z `-O`, tak jak aplikację produkcyjną. Ogólny UI uruchomiono ponownie po ostatnich poprawkach edytora.

## Q/W przy przypisanym wideo

Testy sprawdzają oba kierunki ripple, środek/krawędzie/cały zakres klipu i klip zaczynający się przed utworem. Wyszukiwanie granic montażu korzysta z ujęć, a klip wideo nie uczestniczy w przesuwaniu ani przycinaniu. W zakresie wszystkich wyjść zachowane są początek i długość utworu z wideo oraz identyczne dane przypisania: plik, pozycja timeline, Source In/Out, metadane, proxy i legacy videoPath. Mapowanie klatki końca utworu na materiał źródłowy nie zmienia się. Ujęcia i markery zamykają wycięty przedział; późniejsze utwory zachowują absolutny TC.

Nowe 18 kontroli AppStore obejmuje także niedostępne ścieżki/pliki proxy, MXF bez rozpoznanych metadanych, wideo z osobnym audio, wybór zakresu wyjść, dokładne Undo/Redo i jeden krok historii. Edycja nie wymaga otwierania lub badania medium. Testy potwierdzają brak niezamierzonego startu transportu lub poleceń sprzętowych oraz respektowanie ARM, hasła, LTC-follow, REC i trwającego otwierania projektu. Zwykła walidacja danych projektu nadal odrzuca uszkodzone pola segmentu atomowo.

Utwór bez wideo zachowuje dotychczasowe skracanie. Samodzielne reference audio zachowuje wcześniejszą blokadę globalnego ripple; zakres pojedynczego wyjścia oraz Option-Q/Option-W pozostają dostępne.

## Mały edytor i obsługa myszy

Rzeczywiste zdarzenia opublikowane do AppKit otwierają NSPopover po dwukliku korpusu lub krawędzi. Próby obejmują Camera lanes, Edit track, całą setlistę, zoom od 25 do 0,1 px/s, gęsty przegląd oraz długi blok częściowo poza ekranem. Kotwica jest miejscem dwukliku w widocznej części. Gęsty przegląd wybiera rzeczywiste ujęcie pod myszą, nawet gdy nie jest reprezentantem agregatu; liczba natywnych widoków pozostaje ograniczona.

Edytor obejmuje nazwę/paletę, opis, kamerę, wyjście, początek TC i dokładną długość. Nazwa otrzymuje fokus po otwarciu. J/K/L wpisują tekst, a Enter zapisuje wszystkie zmiany jednym Undo. Przejście między polami aktualizuje szkic; Shift+Enter dodaje wiersz. Escape i rzeczywisty klik poza oknem odrzucają szkic. Full editor przenosi niezapisany szkic i oryginalne warunki walidacji. Sprawdzono długości powyżej 1853 klatek, przedłużenie właściwego utworu, granicę następnego utworu, kolizje wyjść, usunięte kamery/utwór, zmianę FPS, blokadę, ARM oraz zdalną zmianę oryginalnego ujęcia.

Wybranie ujęcia przyszłego utworu nie przełącza realizowanego utworu i nie przewija zegara. Zmiany kamery nie zmieniają wyjścia. Dotychczasowe przeciąganie, resize, snap do wskaźnika przy wyłączonym magnesie sąsiadów, anulowanie i skróty nadal przechodzą ścisłe testy.

## Naprawy wykryte w czasie kontroli

- Jawne nadanie fokusu po pokazaniu popover zapewnia natychmiastowe pisanie; opóźniony autofocus nie nadpisuje nowego fokusu operatora.
- Zewnętrzny wybór nazwy z palety synchronizuje aktywne natywne pole. Odświeżenie AppStore bez zmiany modelu nie nadpisuje znaku przed powiadomieniem natywnego edytora.
- Callback zamkniętego hosting view jest związany z identyfikatorem swojego żądania; nie może zamknąć kolejnego edytora. Stare powiadomienie NSPopover również nie czyści nowej sesji.
- Ostatnie zamknięcie zachowuje fokus uzyskany przez inne pole tekstowe. Kotwica częściowo widocznego ujęcia korzysta z klikniętego punktu.

W harnessie potwierdzano faktyczne dostarczenie zdarzeń, obsługiwano keyDown/keyUp i pobierano aktualny NSView po przebudowie timeline. Wcześniejsze próby mogły ponownie przeciągać nieaktualny widok albo uruchamiać syntetyczne unordered okno z nadpisanym `isKeyWindow` przed próbą rzeczywistego okna. Końcowe asercje zachowują dokładne wartości czasu/kamery/Undo i całość projektu; nie zostały osłabione. Diagnostycznych i nieudanych przebiegów nie dodano do wyniku.

## Dokumentacja i pakiet

Podręczniki PL/EN mają po **49 stron**, przewodniki Companion po **16**, dzienniki zmian po **7** — razem **144 strony**. Każda finalna strona jest wyrenderowana; wszystkie 78 kontroli dokumentów zaliczono. Sprawdzono ilustrację edytora, diagram Q/W, skróty, spisy/zakładki, znaki, marginesy i odrębną strefę stopki. Finalny screenshot jest identyczny z obrazem natywnego QA. [QA PDF i hashe renderów](qa/2026-10-14-v0.9.1/documentation-qa.json), [przegląd wizualny](qa/2026-10-14-v0.9.1/documentation-visual-review.md).

Pakiet **0.9.1 (20)** przeszedł `codesign --verify --deep --strict`; architektura **arm64**, minimum **macOS 14.0**. SHA-256 podpisanej binarki: `284d6bf4213f3aad29b625627f21845b853693ef23bde51ecf92218da7245359`. Wszystkie sekcje kodu/danych podpisanej binarki odpowiadają kompilacji release. Po 1062 klucze PL/EN są zgodne między JSON, strings i zasobami pakietu. Sześć PDF-ów w pakiecie odpowiada plikom output; zaakceptowana ikona 3D i ICNS zachowały hashe. 266 zamrożonych plików wejściowych pozostało bez zmian podczas pakowania. [Kontrola pakietu](qa/2026-10-14-v0.9.1/package-content.json), [build](qa/2026-10-14-v0.9.1/package-build-final.log).

Schemat projektu 1, Companion 0.2.0, API 0.5 i Feedback 1 pozostają zgodne. Nie dodano okresowych seeków ani zmian prędkości do odtwarzania audio. Zapisz obecną pracę przed ponownym uruchomieniem `build/KosaEdit.app`.

## Zakres fizycznej weryfikacji

Testy tego wydania używały prywatnych preferencji, inert adapterów i własnego schowka. Prywatne widoczne okna zamknięto. Działającej aplikacji i niezapisanego projektu użytkownika nie zmieniano ani nie restartowano. Nie podłączano fizycznego ATEM, LTC, capture ani sesji Companion; nie wykonywano odsłuchu SSL 2+/MacBooka. Wynik jest potwierdzeniem programowym nowych funkcji, a odbiór w zestawie produkcyjnym pozostaje osobną próbą.

## English

**1760 independent software checks passed, zero final failures.** The eight final suites above include Core302/37, AppStore196, general UI369 and native mouse/quick-editor316. Twenty-nine identical command-fixture checks shared by the two UI suites are counted once. Historical totals, diagnostic runs, optional skips and document/package checks are excluded.

Q/W edits cues and markers while keeping a video-linked song’s start/duration and every reference-video field unchanged. Missing files, legacy paths, unknown MXF metadata, additional audio and source placement do not block it. Route-only scope, audio-only guards and later-song absolute timing retain their existing rules. Complete project validation, operational guards and exact Undo/Redo were exercised.

Native posted events verify the anchored quick editor at all tested zoom levels, in camera/route/setlist/dense views and partially clipped long shots. Enter saves one atomic draft, Escape/outside click cancels, full-editor handoff retains the unsaved draft, and native fields keep text shortcuts. Tests caught and fixed initial focus, external palette synchronization, typed-character overwrite and stale popover callback races. All original drag/snap/keyboard assertions pass in the optimized harness.

Six bilingual PDFs provide 144 rendered and inspected pages. The arm64/macOS14+ package passes strict signing and code/data-section checks; all localizations, PDFs and the approved icon match their frozen inputs. No user show was changed or restarted. Physical mixer/LTC/capture/Companion acceptance and audible reference-audio testing were outside this software-only run.

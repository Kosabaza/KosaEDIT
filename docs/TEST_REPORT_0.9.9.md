# KosaEdit 0.9.9 (31) - edycja timeline i Companion

18 października 2026. Wersja poprzednia: 0.9.8 (30).

## Zakres zmian

Timeline ma menu kopiowania/wklejania nazwy, opisu i obu pól. Pojedyncze pola współpracują ze zwykłym tekstem; wersjonowana para zachowuje dokładne granice, Unicode, akapity i puste wartości. Wklejenie dotyczy ujęcia wskazanego menu, również przy większym zaznaczeniu. Nie zmienia czasu, kamery, trasy, przejścia ani mediów i jest pojedynczą operacją metadanych Undo. Dotychczasowe Cmd+C/Cmd+V kopiuje całe główne ujęcie.

Prostokąt rozpoczynany na pustym obszarze torów wybiera wiele ujęć. Shift+klik dodaje/usuwa jedno, Shift+przeciągnięcie dodaje do wyboru, Escape anuluje prostokąt. Camera lanes i Edit track obsługują wiele wyjść i Whole setlist. Delete/Backspace przy fokusie timeline i menu usuwają wybór jednym Undo. Zaznaczenie zachowuje główne ujęcie Inspectora; samo nie przesuwa zegara. Zaznaczanie działa także przy zablokowanej edycji, a zmiany nadal wymagają uprawnień projektu. Projekt/sesja chronią przed starymi callbackami po ponownym otwarciu pliku.

Companion 0.3.0 / API 0.6 dodaje navigate, edit-cue i camera-default-title. Metadane można ustawiać z tekstu/zmiennych; wymagane są projekt, sesja i oczekiwane poprzednie wartości. Aktualizacje obu pól są atomowe. Feedback obejmuje opisy ujęć, domyślne nazwy REC kamer, blokadę, uprawnienia i liczbę zaznaczonych ujęć. Starsze akcje zachowują identyfikatory. Odrzucone polecenia i utrata połączenia nie wywołują automatycznego ponawiania.

Niezależny przegląd wykrył niespójność dawnego limitu całego HTTP 64 KiB z czterema dopuszczalnymi polami metadanych. Naprawiono ją przed wydaniem: pełne żądanie ma limit 2 MiB, nagłówki osobno 64 KiB. Serwer sprawdza ramkę bajtowo i dekoduje kompletną treść UTF-8 raz. Test rzeczywistego POST obejmuje maksymalnie escapowane pola, ich zastępowanie, czyszczenie i odrzucanie przekroczeń 413.

## Weryfikacja

Pełne logi: `docs/qa/2026-10-18-timeline-companion/`. Poniższe zestawy mają różne jednostki kontroli; nie sumujemy ich jako jednego benchmarku.

| Zestaw | Wynik | Log |
|---|---:|---|
| Core, pełny końcowy pakiet | 410 testów / 52 zestawy / 0 błędów | core-final.log |
| AppStore: zapis, historia, sesje, uprawnienia, metadane | 360 / 0 | appstore-final.log |
| Rzeczywiste natywne kontrolki timeline | 40 / 0 | timeline-multiselect-ui.log |
| Klawiatura timeline | 144 / 0 | timeline-keyboard.log |
| Cache i indeksy timeline | 69 / 0 | render-cache.log |
| Natywny host i interpolacja timeline | 58 / 0 | timeline-host.log |
| Rzeczywiste HTTP do wydzielonego serwera | 85 / 0 | api-envelope.log |
| Parser/feedback, w tym brak ujawniania sekretów | 24 / 0 | remote-parser.log |
| Moduł Companion ze źródeł | 31 / 0 | companion-module-envelope.log |
| Wygenerowany moduł Companion, IPC | 1 / 0, manifest poprawny | companion-module-envelope.log |

12 nowych scenariuszy AppStore obejmuje invariant głównego i wielokrotnego zaznaczenia, Shift, edycję między utworami/trasami, jedno Undo usunięcia, usuwanie nieaktualnych ID, zmianę sesji, dokładną treść schowka, prywatne pasteboardy, granice danych, blokady i brak resetu Conductor/mediów po metadanych. 9 scenariuszy Companion sprawdza atomowy zapis, CAS, sesję, uprawnienia, domyślne nazwy i normalną nawigację oraz blokady LTC/REC. Asynchroniczny test publikacji sprawdza spójny snapshot identyfikatorów, wyboru dwóch ujęć, kamery i uprawnień podczas zapisu dokumentu.

Fixture natywne montuje rzeczywisty CameraTimelineView i hierarchię AppKit. Sprawdza hitTest nakładki względem faktycznych uchwytów, ruch klocka o sekundę, rozciągnięcie krawędzi o 25 klatek, dwuklik, zaznaczanie w obu kierunkach, Shift, klawisze usuwania i niezależny edytor tekstowy. Gęsty widok ma 1000 rzeczywistych ujęć; wybór korzysta z ich przedziałów poniżej piksela, a nie reprezentantów zgrupowanych kolumn. Stare callbacki po otwarciu nowej sesji są odrzucane. Test wysyła syntetyczne zdarzenia do prywatnych kontrolek; nie jest próbą fizycznej myszy na ekranie operatora.

## Wydajność i granice próby

Biały obrys zaznaczenia ma osobną statyczną warstwę. Czerwone podświetlenie aktywności obserwuje wyłącznie aktywne ID i nie skanuje całego zaznaczenia na każdym cięciu. W fixture 64 000 ID spoza toru redukuje się do jednego lokalnego zaznaczenia. 10 000 projekcji aktywności trwało 7,258 ms łącznie; 100 natywnych zmian aktywnego ujęcia nie wymieniło hostowanego korzenia. To diagnostyka struktury i CPU całej pętli, nie FPS ani opóźnienie fizycznego miksera. Dotychczasowe optymalizacje LTC, zegara i ATEM pozostają zachowane.

Wszystkie nowe testy używały inertnych adaptorów, prywatnych projektów i schowków. Prywatne okno UI blokuje każdą próbę order/sheet, z końcowymi licznikami 0 i faktyczną niewidocznością. Nie uruchamiano, nie aktywowano i nie restartowano użytkowej KosaEdit; nie podłączano fizycznego ATEM, HyperDeck, LTC audio ani capture. Próbę sprzętową należy wykonać na własnym zestawie po zapisaniu pracy i ręcznym restarcie nowego pakietu.

## English summary

Build 31 adds field-only name/description clipboard actions, marquee and Shift selection, and one-Undo batch deletion. Native mouse editing and text-field keys remain functional. Companion 0.3.0 / API 0.6 adds guarded cue metadata/default-title edits, frame/cut navigation and selection/edit feedback. The HTTP envelope now supports all valid text fields, including escaped old/new values, under a 2 MiB total and 64 KiB header limit. All listed software checks pass. Static selection decoration is separate from the observed activity layer; the diagnostic is not a hardware latency or FPS measurement. Tests use inert devices, private invisible controls and isolated network servers, without controlling the user's running application.


## Dokumentacja PDF

Zaktualizowano sześć publikacji PL/EN: Manual 75/74 strony, Companion 20/20 i Changelog 25/25; razem 239 stron. Wszystkie 239 stron wyrenderowano do PNG, 348 kontroli treści i granic tekstu przeszło bez błędu. Obejrzano arkusze kontaktowe i nowe strony w pełnym rozmiarze. Zawartość obejmuje nową pracę myszką/klawiaturą, schemat wyboru, różnice tekstowego i pełnego schowka, przykłady JSON oraz ograniczenia i konfigurację Companion. Źródła, generatory, obrazy i gotowe PDF mają osobne zamrożenie SHA-256 w katalogu QA. Dziennik porównuje 0.9.9 z 0.9.8 i zachowuje wcześniejszą historię.


## Gotowy pakiet

`build/KosaEdit.app`: **0.9.9 (31), arm64, macOS 14+**, kompilacja Release i lokalny podpis ad hoc. Pakiet zawiera 1428 zgodnych kluczy EN/PL, wszystkie sześć PDF i moduł Companion 0.3.0, zachowuje zaakceptowaną ikonę 3D. SHA-256 podpisanego executable: `60809028889f0595669414a5305aaa6a4d0e8d02ff2967d6f6c782dfb293be67`. Moduł Companion: `ada0b26b7f1de809b31e60812722a6976fd63275f79cf62e0cd163908c4531ca`. Kod/dane Mach-O, zasoby, dokumentacja i archiwum są objęte kontrolą zgodności z buildem oraz zamrożeniem źródeł: [wynik](qa/2026-10-18-timeline-companion/package-content.json). Gotowego pakietu nie uruchamiano. Zapisz projekt i uruchom aplikację ponownie; moduł 0.3.0 zaimportuj w Companion.

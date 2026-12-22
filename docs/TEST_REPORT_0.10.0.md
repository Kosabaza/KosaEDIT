# KosaEdit 0.10.0 (33) - raport weryfikacji

Data: 2026-10-18. Zakres: siedem narzędzi szybkiego opisywania ujęć, spójna edycja grupy i płynność pracy podczas odtwarzania. Logi: `docs/qa/2026-10-18-shot-description-workflow/`.

## Zmiana i zasady działania

Centrum opisów zawiera kolejkę, tryb kolejnych ujęć, Batch, Favorites i Composer. Paleta przy bloku i pola opisu przeszukują listy przypisane do kamery, ulubione i ostatnie wybory. Jedno polecenie kopiuje najbliższy wcześniejszy niepusty opis tej kamery w utworze. Menu ujęcia pozwala wybrać wszystkie ujęcia kamery w utworze.

Ulubione, przypisania i sloty skrótów, ostatnie wybory, banki zwrotów i flagi kontroli stanowią dane projektu. Zmiana biblioteki nie zmienia tekstów wcześniej przypisanych do ujęć. Starsze pliki schema 1 otrzymują wartości domyślne. Walidacja ogranicza katalogi, rozmiary tekstu, przypisania kamer i kolizje slotów; usuwanie źródeł/ujęć czyści odwołania.

Zbiorcza nazwa/opis jest atomowym porównaniem zapamiętanych celów i jednym krokiem Undo, wraz z historią ostatnich opisów i zdjęciem flag kontroli. Zmiana projektu/sesji, nieaktualny tekst lub niedozwolona edycja odrzucają całość. Undo/Redo metadanych zachowują bieżący transport, tożsamość odtwarzaczy i reguły ochrony projektu.

## Wyniki regresji

| Zestaw | Wynik | Log |
| --- | --- | --- |
| Core, pełny pakiet | 431 testów / 54 zestawy / 0 błędów | core.log |
| AppStore i zapis projektu | 414 / 0 | appstore.log |
| Klawiatura i fokus timeline | 175 / 0 | keyboard.log |
| Natywne okna centrum, paleta i wielowierszowy edytor | 38 / 0 | description-ui.log |
| Cache rysowania timeline | 69 / 0 | render-cache.log |
| Rzeczywisty serwer HTTP z inertnymi urządzeniami | 92 / 0 | api.log |
| Moduł Companion + IPC zapakowanego modułu | 37 + 1 / 0 | companion-module.log |

Natywne testy potwierdzają automatyczny fokus pola opisu, Enter zapisujący i wybierający kolejne ujęcie, zachowanie fokusu i Shift+Enter wstawiający nowy wiersz. Testy przekazują sterowanie pętli zdarzeń macOS, aby faktycznie wykonać odroczone polecenia fokusu. Wszystkie prywatne okna pozostały fizycznie niewidoczne, z zerową liczbą prób wyświetlenia.

Nowe testy obejmują zgodność starych/nowych plików, zapis/odzyskiwanie danych centrum, Unicode i tekst wielowierszowy, limity, globalne i rozdzielone sloty kamer, brak kamer, atomową grupę i jej historię, konflikty sesji/tekstu, blokady hasłem/ARM, puste opisy, kolejkę z wieloma powodami i nawigację przy identycznym TC na różnych wyjściach. Test lokalnych slotów sprawdza świadome odrzucenie grupy wymagającej różnych instrukcji i zastosowanie wspólnego ulubionego z jednym Undo.

Domyślne polecenia opisów to Cmd+Shift+D/E/P; ulubione Cmd+Control+1-9. Dostępne cztery grupy modyfikatorów: Command+Shift, Command+Option, Command+Control i Control+Option. Testy klawiatury sprawdzają domyślne i zmienione modyfikatory, sloty 1-9, brak autorepeat otwierający kolejne okna oraz zachowanie zwykłego wpisywania w polach i działania J/K/L, Q/W, strzałek i schowka. Ustawienia skrótów przechodzą eksport/import preferencji oraz konfigurację projektu.

## Wydajność i izolacja od odtwarzania

Model okna opisów obserwuje dokument i uprawnienia, a nie częste zmiany zegara. Kolejka i biblioteki przeliczają się przy zmianie danych lub filtrów. Wyszukiwanie filtruje niezmienny indeks w tle, anuluje starsze zapytania, pokazuje maksymalnie 120 wyników i odrzuca ich zastosowanie podczas oczekiwania na nowe wyniki.

Projekcja Companion utrzymuje podsumowania ulubionych, liczniki kolejki i indeks zaznaczonego ujęcia według rewizji projektu. Aktualizacje zegara i cięcia korzystają z cache; nie skanują ponownie całego projektu. Feedback nie przesyła pełnej biblioteki instrukcji w każdym odpytywaniu.

Testy AppStore sprawdzają niezmienione liczniki aktualizacji Conductor, seek, próbkę zegara i identyfikator odtwarzacza po edycji metadanych, Undo/Redo i przejściu do kolejnego ujęcia. Test okna wykonuje 1000 zmian zegara/aktywnej kamery bez przebudowy jego modelu dokumentu. Test cache timeline zachowuje oddzielenie statycznego rysunku od aktywnych ujęć i limit natywnych kontrolek przy gęstym projekcie.

To weryfikacja zachowania i regresji programowych. Nie wykonano nowego pomiaru FPS, odsłuchu na urządzeniach ani opóźnienia fizycznego ATEM. Testy korzystały z prywatnych projektów, inertnych adaptorów i prywatnych okien bez pokazywania na ekranie. Aplikacja użytkownika i fizyczne urządzenia nie były uruchamiane ani sterowane.

## Companion i dokumentacja

Moduł 0.4.0 / API 0.7 / Feedback 1 zachowuje poprzednie akcje i dodaje ulubiony opis, wcześniejszy opis, flagę kontroli oraz poprzednie/następne ujęcie kolejki bez seek. Presety DESC 1-9 mają etykiety właściwe dla zaznaczonej kamery. Polecenia zachowują tożsamość projektu/sesji i oczekiwany poprzedni tekst/flagę/zaznaczenie. Limity HTTP 2 MiB i nagłówków 64 KiB pozostają.

Sześć podręczników i dzienników PL/EN obejmuje nowe funkcje, skróty, konfigurację i limity. Łącznie 267 stron: podręczniki PL/EN 83/82, Companion 23/23, dzienniki 28/28; 502 kontroli wszystkich stron, zero błędów. Przejrzano 34 arkusze kontaktowe i 22 pełne strony nowej dokumentacji. Natywne ilustracje pochodzą wyłącznie z prywatnych projektów testowych. Weryfikacja każdej strony i zamrożenie źródeł dokumentacji znajdują się w podkatalogu `documentation`.

## English summary

The seven writing aids provide a camera-filtered search palette, sequential editing without seeking, atomic batch text edits, a configurable phrase composer, camera favorites with keyboard/Stream Deck slots, previous-camera description copying and a filtered review queue. Project data, recovery and metadata Undo/Redo remain consistent. Revision caches isolate writing tools and Companion summaries from clock/camera updates. Software gates exercise stale-session/text conflicts, editing permissions, real HTTP and packaged module IPC without controlling production hardware or the user's app. Physical acceptance and new FPS/latency measurements remain separate.

## Pakiet

`build/KosaEdit.app`: **0.10.0 (33), arm64, macOS 14+**, Release i lokalny podpis ad hoc. Pakiet zawiera **1543** zgodne klucze EN/PL, sześć aktualnych PDF, zaakceptowaną ikonę 3D i moduł Companion 0.4.0. SHA-256 executable: `9d4b1c2878c4d4687cb2b877b947f6b6c37027cb3b2fe94de7545a66e02eea80`. SHA-256 archiwum modułu: `cd2a7d21a27b2296b594fa67cb187b5cf56fbbb3902ba6d3daa653c6c38dcae8`.

[Weryfikacja pakietu](qa/2026-10-18-shot-description-workflow/package-content.json) porównuje sekcje kodu/danych z buildem, podpis, aktualne Info.plist, zasoby językowe, sześć PDF i archiwum oraz hashe zamrożonych źródeł. Log kompilacji Release: release.log; log składania pakietu: package-build.log. Po zapisaniu pracy uruchom nowy pakiet ręcznie i sprawdź nowe narzędzia w kopii swojego projektu.

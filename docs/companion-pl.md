# KosaEdit
Bitfocus Companion i integracja sieciowa
PL | 0.12.1 (38) | Module 0.4.1 | API 0.7 / Feedback 1 | 2026-10-20

Pełna instrukcja konfiguracji i pracy modułu KosaEdit Control 0.4.1, HTTP API 0.7 i feedbacku 1. Najpierw przygotuj prywatny projekt próbny, potem przejdź do fizycznych wyjść realizacji. Pakiet jest dostarczany lokalnie z KosaEdit; nie jest modułem certyfikowanym przez Bitfocus.

[page]
[toc]

## 1. Instalacja i połączenie
Wersja **0.12.1 (38)** zawiera moduł **0.4.1**, **API 0.7 / Feedback 1**. Nowe akcje przypisują ulubione opisy kamer, kopiują opis poprzedniego ujęcia tej samej kamery, oznaczają przegląd oraz wybierają kolejne ujęcie do opisania bez przewijania zegara. Nawigacja klatka/cięcie, edycja tekstów, domyślne tytuły REC i J/K/L do 8x pozostają. Nowe akcje opisów wymagają KosaEdit 0.10.0/API 0.7; dotychczasowa edycja działa od API 0.6. Projekt otwiera się zatrzymany i rozbrojony przy 1x; uruchom serwer jawnie z zapisanym tokenem/portami.

1. Użyj Companion **4.1.4 lub nowszego** z obsługą modułów Node 22. W Companion → Modules wybierz **Import module package** i wskaż `output/companion/companion-module-kosaedit-control-0.4.1.tgz` z katalogu KosaEdit.
2. Dodaj połączenie **KosaEdit**. Moduł jest prywatną integracją dołączoną do aplikacji; nie wymaga wpisu w sklepie modułów.
3. W KosaEdit uruchom serwer w Ustawienia → Sterowanie sieciowe. Ustaw port HTTP i skopiuj **Companion control token / Token sterowania Companion**.
4. W połączeniu Companion ustaw adres Maca (bez `http://`), port i token. Początkowo pozostaw odpytywanie co **200 ms**. Po odebraniu aktualnego stanu połączenie będzie zielone.
5. Z Presets → KosaEdit przeciągnij na stronę przyciski **ARM**, **DISARM**, **REC**, **LTC**, **LTC IN** i status miksera. Presety kamer są pobierane z projektu, maksymalnie 40.
6. Dla innego M/E lub AUX zmień zarówno akcję kamery, jak i feedback **Camera currently on output** w przycisku. Numery wyjść zaczynają się od 1; ID kamer są numerami KosaEdit.

Presety pokazują odebrany stan i mają czerwone nadpisanie **OFFLINE**. ARM/REC świecą na czerwono przy aktywności; DISARM/LTC/połączenie na zielono; PAUSED i tryb próby na bursztynowo. Kolory można zmienić w zakładce Feedbacks przycisku. Dostępność API i połączenie z mikserem to oddzielne wskaźniki. Brak połączenia z API nie oznacza potwierdzonego rozbrojenia automatyki.

Instalacja korzysta z [oficjalnej instrukcji modułów Companion](https://companion.free/user-guide/v4.1/modules/). Kod i pomoc modułu znajdują się w `Integrations/Companion/companion-module-kosaedit-control`. Import paczki wykonujesz samodzielnie; KosaEdit nie zmienia istniejących połączeń Companion.

### Wyrównanie timeline przy zoomie w 0.12.1
Lokalny timeline zachowuje wspólną poziomą oś czasu długich bloków Program, Preview i AUX podczas zoomu, także gdy blok jest szerszy od przygotowanego fragmentu widoku. To poprawka geometrii wyświetlania; czasy projektu, trasy, ręczna nawigacja i polecenia sterowania zachowują dotychczasowe działanie. **Moduł 0.4.1 / API 0.7 / Feedback 1** pozostają bez zmian, więc zainstalowany pakiet 0.4.1 nie wymaga ponownego importu dla tej poprawki.

### Poprawka natywnego timeline 0.10.1
KosaEdit **0.12.1 (38)** zachowuje poprawkę przeciągania wskaźnika i wszystkie dotychczasowe akcje. Zainstaluj pakiet **0.4.1**, aby uzyskać priorytet STOP/DISARM, TTL i odrzucanie nieaktualnych poleceń. **API 0.7 / Feedback 1**, schemat projektu i ID akcji pozostają zgodne; starszy moduł 0.4.0 nadal może się połączyć, lecz nowa kolejka wymaga aktualizacji pakietu.

### Kompaktowy lokalny panel serwera
Network server przy szerokości od 430 pkt, lub od 320 pkt i wysokości do 180 pkt, rozmieszcza status/HTTP/OSC i kompaktowe przyciski obok siebie; wąski albo wysoki panel boczny pozostaje pionowy. Koło zębate otwiera Network control, a symbol modułu ma pełną podpowiedź. Zmiana położenia/rozmiaru nie uruchamia serwera, nie zmienia portów/tokena i nie rozszerza API. Start nadal jest jawny.

Capture lokalnie oferuje **Record video…** dla samego obrazu: brak przypisanego wejścia audio kamery/USB albo **No audio · video only**. Przy wybranym/osadzonym dźwięku **Record video + audio…** nadal wymaga jego próbek. **capture-record-stop** kończy oba tryby MOV; moduł nadal nie wybiera pliku ani nie uruchamia nagrania. To nie zmienia **record-start / record-stop** ani niezależnego WAV.

### Preferences, HyperDeck i dopasowanie wideo
**Cmd+,** lub **Workspace > Preferences…** otwiera wspólne ustawienia z wyszukiwaniem 19 sekcji. Przycisk panelu nadal wskazuje właściwą sekcję. **Preferences > HyperDeck** konfiguruje osobne połączenie TCP, domyślnie 9993, transport, Record i jawne Follow application timeline. Moduł Companion 0.4.1 nie dodaje dedykowanych akcji ani feedbacku HyperDeck. Po lokalnym włączeniu follow zmiany zegara przez istniejące Play/Stop/seek mogą prowadzić jego odtwarzanie; follow nigdy nie rozpoczyna Record. Rozłączenie/projekt wyłącza ten tryb, a otwarcie projektu nie łączy urządzenia.

**Preferences > Match video by audio** to lokalna analiza muzyki i ścieżki wideo tego samego wykonania. Wybiera się 4-90 s referencji, ocenia propozycje Similarity, otwiera wymagany wyciszony Preview candidate i jawnie Apply matched segment. Audio, timecode i ujęcia pozostają. Nie ma zdalnego importu plików, zatwierdzenia dopasowania ani nowego feedbacku analizy. Wynik wstępny nie potwierdza zgodności obrazu; sprawdź go na Macu i zapisz projekt.

### Nagranie muzyki i importowane pliki LTC
**Import songs from LTC WAV…** lokalnie tworzy utwory; muzykę przypisujesz osobno. LTC nie jest odtwarzany. Companion nie wybiera/importuje plików Maca; po zatwierdzeniu działają dotychczasowe akcje utworów i seek.

Utwory importowane z LTC WAV są dopisywane według końcowego początku timecode, także po edycji. Ręczna kolejność istniejącej setlisty pozostaje. Po dodaniu lub ułożeniu piosenek sprawdź przyciski oparte na indeksie; select-song z songID wskazuje konkretny utwór niezależnie od pozycji.

**Listening source** zapisuje się dla utworu: Automatic preferuje jego przypisane audio; **Song audio recording** lub **Reference video audio** wskazuje źródło jawnie. Słychać jedno, a obraz pozostaje. Dotychczasowe mute, volume i audio-output dotyczą wybranego źródła. J/K/L prowadzi zegar; dźwięk wstecz pozostaje wyciszony. Sprawdź gotowość pliku/źródła na Macu i zapisz projekt.

### Lokalny zapis WAV i kontekst utworu
**Audio file recording** w LTC input, Capture / recording albo Preferences > Capture udostępnia dwa lokalne tryby. **Record received LTC…** zapisuje monitorowany sygnał do surowego WAV. **Record audio + timecode…** korzysta z osobno wybranego wejścia, Mono/Stereo oraz własnego Start/Stop i zapisuje PCM 24-bit z TC pierwszej próbki w BWF. Metadane wynikają z zegara realizacji, w tym Follow LTC i offsetu. Jeśli podczas nagrania zmienia się zegar, zachowaj WAV oraz `.wav.clock-events.json` razem.

**record-start / record-stop** nadal sterują wyłącznie zapisem przełączeń do timeline. Nie uruchamiają ani nie zatrzymują obu WAV. **capture-record-stop** pozostaje poleceniem dla capture MOV. Wybór pliku i sterowanie WAV są lokalne; moduł 0.4.1 nie dodaje akcji WAV ani osobnego feedbacku WAV. Przed końcem realizacji sprawdź status każdego zapisu na Macu.

Lokalne **Automatically place finished audio by timecode** jest domyślnie włączone. Ukończone zakresy 1x naprzód z pozycjami próbek są linkowane do pasujących utworów z In/Out; pusta setlista może utworzyć utwory z nagrania. Istniejące audio jest zachowane do **Replace audio in selected song**. Pauza/wstecz/inne szybkości i niejednoznaczne fragmenty są zgłaszane do ręcznego przypisania. Blokada edycji, REC i operacja dokumentu odkładają kolejkę FIFO; Save/recovery zachowuje ją oraz współrzędne ostatniego źródła. **Place recorded audio** i pola zakresu są lokalne. Companion nie importuje tych plików i nie dodaje akcji placement.

Opis i osiem etykiet kolorystycznych zapisują się lokalnie z utworem. Szczegółowe `GET /api/state` zawiera `sceneDescription` i `sceneColor`, a tablet respektuje **Show song descriptions** w konfiguracji operatora. Istniejąca zmienna song Companion pozostaje nazwą utworu; nie jest nową zmienną opisu. Opis/kolor nie zmienia mapowania nazw kamer, UUID ujęć ani indeksów setlisty.

Nowy projekt ma 10 kamer, brak utworów i włączone Rehearsal outputs. Dodaj/importuj utwory lokalnie przed przypisaniem przycisków pozycji setlisty. Zmiana projektu przebudowuje natywny timeline i unieważnia zdarzenia starego dokumentu. Zapisz i sprawdź pasek nowego pliku przed wznowieniem. Dwuklik utworu podczas odtwarzania wewnętrznego zachowuje szybkość shuttle z dotychczasowymi blokadami Follow LTC/REC.

### Nowość 0.11.0: oddzielne dostępy podglądu
W **Preferences > Network control > Network access roles** utwórz nazwany link operatora do jednej kamery albo All upcoming cameras. Link reżysera również jest tylko do podglądu i obejmuje wszystkie kamery. Copy operator link w panelu Network server używa teraz tokenu reżysera: pozwala wybrać kamerę bez nadawania poleceń sterowania.

W Companion użyj **Companion control token > Copy token**. Dotychczasowe połączenie zachowuje wcześniejszy token, dopóki włączone jest **Allow existing HTTP / OSC control token**. Dedykowany token obsługuje HTTP i OSC. Moduł **0.4.1 / API 0.7 / Feedback 1** zachowuje ID; zaimportuj pakiet 0.4.1, aby otrzymać usprawnienia kolejki.

Revoke link albo usunięcie dostępu operatora natychmiast unieważnia adres. Revoke all monitor links zmienia wszystkie tokeny podglądu i zachowuje nazwy/przypisania; potem skopiuj nowe adresy. Rotate control token wymaga aktualizacji Companion. Unieważnienie nie cofa wysłanego polecenia sprzętowego. Projekt i kopie odzyskiwania zapisują tokeny bez szyfrowania.

`GET /api/session` zwraca role, cameraID, readOnly i canControl bez tokenów. Podgląd `/api/state` pomija dane edycji zaznaczenia, urządzenia audio i szczegóły odtwarzacza. Link jednej kamery filtruje instrukcje na serwerze; zmiana camera/view/control w adresie nie rozszerza dostępu. `/api/control` i `/api/feedback` wymagają tokenu sterowania.

### Dodatki do lokalnego montażu
Edytor ma grupowe Cmd+C/V i przeciąganie grupy, Option+przeciągnięcie wspólnej krawędzi do rolling, podział Cmd+B, korektę cięcia Option+Left/Right o klatkę (z Shift: pięć) i projektową widoczność/blokady edycji torów kamera/wyjście. Moduł 0.4.1 nie dodaje zdalnego wklejania grupy, rolling, podziału ani blokad. Dotychczasowe akcje metadanych respektują właściwe uprawnienia edycji.

## 2. Feedback i układ przycisków
Feedback obejmuje również editing_allowed, project_locked i cues_selected. Dotychczasowe wskaźniki obejmują ARM/DISARM/PAUSED, działanie zegara, zapis przełączeń podczas próby, nagrywanie obrazu i dźwięku, podążanie za LTC, monitorowanie LTC, obecność przychodzącego LTC, połączenie z mikserem, tryb próby, kamerę na wybranym Program/Preview/AUX i uprawnienie do sterowania wyjściem. Ta sama kamera może podświetlać kilka wyjść jednocześnie. Wskaźnik przychodzącego LTC działa również przy wyłączonym podążaniu.

Główny pasek KosaEdit udostępnia **LTC LOCK ON/OFF (WŁ./WYŁ.)** obok ARM. Steruje tym samym podążaniem co akcja/feedback LTC w Companion, niezależnie od monitorowania sygnału LTC IN. ON może obejmować Waiting for LTC albo Internal holdover. **REC ON/OFF/Pending (NAGR. WŁ./WYŁ./Oczekiwanie)** opisuje lokalny zapis przełączeń: start staje się czerwony po potwierdzeniu najnowszej komendy, a stop pozostaje czerwony do potwierdzenia. To osobny stan od capture_recording; sam wskaźnik nie wymaga innej komendy REC.

W treści przycisku możesz wpisać `$(kosaedit:timecode)`, `$(kosaedit:song)` lub `$(kosaedit:received_timecode)`, zastępując `kosaedit` etykietą własnego połączenia. Zmienne obejmują także `online`, `armed`, `automation`, `running`, `recording`, `capture_recording`, `capture_phase`, `ltc_following`, `ltc_signal`, `ltc_monitoring`, `switcher_connected`, `switcher_status`, `clock`, `show`, `song`, `song_id`, `state_age_ms` i `last_command_error`.

Dla dostępnych wyjść tworzone są zmienne, np. `program_1_camera`, `program_1_name`, `program_1_input`, `program_1_managed`, `program_1_record`. Te same końcówki stosuje się z `preview_2` lub `aux_3`. `camera` oznacza kamerę projektu, `input` fizyczne wejście miksera. Nieznane lub nieaktualne wartości są czyszczone, aby na przycisku nie pozostała stara kamera.

Moduł odpytuje autoryzowany `GET /api/feedback` (schemat 1), około pięciu razy na sekundę. Błąd żądania unieważnia feedback; brak zmiany czasu publikacji unieważnia go po większej wartości z dwóch sekund i czterech okresów odpytywania. Upływ czasu mierzy Companion, więc różnica zegarów komputerów nie powoduje fałszywego alarmu. Feedback służy do wskaźników operatora; nie do wyzwalania cięć z dokładnością do klatki. Polecenia są jawne, wysyłane kolejno i nie są ponawiane ani odtwarzane po utracie sieci. Samo zaakceptowanie polecenia nie zmienia podświetlenia.

**REC** uruchamia/zatrzymuje zapis przełączeń miksera podczas próby. Nagrywanie obrazu i dźwięku ma feedback; jego miejsce zapisu i uruchomienie ustawiasz lokalnie w Capture. Odrzucone polecenie zobaczysz w `last_command_error`; sprawdź uprawnienia w Output control.

Testy programowe obejmują HTTP i rzeczywisty cykl IPC modułu Companion oraz czyszczenie wskaźników po rozłączeniu. USB fizycznego Stream Decka i opóźnienia ATEM/sieci wymagają próby ze sprzętem.

## 3. Nazwy kamer ze zmiennych ATEM
### Połączenie ATEM jako źródło nazw
1. Otwórz przeglądarkę zmiennych swojego połączenia ATEM w Companion. Skopiuj rzeczywiste zmienne nazw wejść; ich identyfikatory zależą od modułu i Twojej etykiety połączenia.
2. W połączeniu KosaEdit uzupełnij **Camera-name mapping (JSON object)**, np.:

```json
{"1":"$(atem:input_1_name)","2":"$(atem:input_2_name)"}
```

`atem` i `input_1_name` są przykładem, nie gwarantowanymi nazwami zmiennych. Klucze `1` i `2` oznaczają ID kamer KosaEdit. Możesz wpisać także stały tekst zamiast zmiennej.

3. Dodaj preset **SYNC CAM NAMES** albo akcję **Sync configured camera names from Companion variables** i naciśnij przycisk.
4. Sprawdź nazwy w KosaEdit i wybierz Save. Zmiana wszystkich zmapowanych nazw ma **jeden Undo**, zachowuje input ID, ujęcia i przypisania alternatyw oraz działa przy ARM.

**Import one camera name from Companion** przyjmuje jedną kamerę i tekst albo zmienną. Każda wartość mapy jest rozwijana osobno, więc cudzysłowy i polskie znaki pozostają poprawne. Pusta lub nierozwinięta zmienna, nieistniejąca/zdublowana kamera albo nieprawidłowa nazwa odrzuca cały import bez częściowej zmiany. Jedno żądanie importu obsługuje do 40 zmapowanych kamer i 256 znaków nazwy; nie jest to limit kamer całego projektu.

### Pobieranie po połączeniu
**Automatically sync these names after connection / reconnect** jest domyślnie **wyłączone**. Po włączeniu mapa jest stosowana raz po świeżym feedbacku połączenia i po reconnect, a nie co 200 ms. Po zmianie nazwy wejścia naciśnij Sync ponownie. Import może zastąpić ręczne nazwy projektu. Odrzucony import nie jest powtarzany do kolejnego Sync albo nowego połączenia z włączoną opcją.

Identyfikatory dotychczasowych akcji i feedbacku pozostają przy aktualizacji z 0.3.0 do 0.4.1. Starszy moduł nadal działa z nową aplikacją; nowe akcje nawigacji i edycji wymagają KosaEdit 0.9.9/API 0.6. Przy starszej aplikacji moduł zgłasza potrzebę aktualizacji.

### Nazwa kamery a tytuł nagrywanego ujęcia
KosaEdit 0.9.2 pozwala lokalnie ustawić **Domyślną nazwę ujęcia / Default shot name** dla każdej kamery w Ustawienia > Kamery albo w sekcji **Recorded shot names** panelu **Output control**: ręcznie lub z list nazw przypisanych do kamery. Dotychczasowe akcje nazw kamer w Companion zmieniają samą nazwę kamery; własny domyślny tytuł pozostaje bez zmian. Przy pustym ustawieniu nowy nagrany blok korzysta z aktualnej nazwy kamery, także po imporcie z Companion.

**record-start / record-stop** stosują tę samą regułę na wszystkich wybranych trasach Program, Preview i AUX. Tytuł jest kopiowany przy zamknięciu obserwowanego odcinka, także do ostatniego odcinka przy Stop REC. Nazwa zatwierdzona w trakcie REC może objąć odcinek, który jeszcze nie został domknięty; istniejące bloki pozostają bez zmian. Zapisz projekt `.kosaedit` lokalnie, aby zachować domyślny tytuł. Dotyczy to zapisu przełączeń na timeline i nie zmienia nazwy pliku MOV modułu Capture. Nowa akcja camera_default_title edytuje to ustawienie zdalnie przy aktualnej zgodzie na edycję i sprawdzeniu poprzedniej treści; zobacz rozdział 4.

## 4. Zmienne i informacje ujęć
Feedback pokazuje gotowość wideo, faktyczne wyciszenie, oczekujące pytanie o kamerę, kamerę aktywnego ujęcia oraz kierunek zegara. Bieżące ujęcie i rzeczywiste wyjście pozostają różnymi informacjami.

| Grupa | Zmienne |
| --- | --- |
| Kamera i zegar | camera_N_name, playback_speed, playback_direction |
| Ujęcia | current_cue, current_cue_id, current_cue_camera; next_cue, next_cue_id, next_cue_camera, next_cue_timecode |
| Markery | current_marker, next_marker, next_marker_id |
| Wybór kamery | choice_request_id, choice_primary_camera, choice_alternative_camera |
| Odsłuch | media_ready, media_has_audio, audio_muted, audio_effective_muted, audio_volume, audio_output_uid, audio_status |

`audio_muted` to żądane ustawienie; `audio_effective_muted` uwzględnia też faktyczne wyciszenie podglądu. Bieżące ujęcie opisuje pierwszy aktywny wpis; **Camera used in an active timeline cue** sprawdza aktywność kamery na wszystkich przekazanych trasach. Nie zastępuje to feedbacku fizycznego Program/Preview/AUX.

### Nowe akcje edycji w module 0.4.0
| ID akcji | Działanie i opcje |
| --- | --- |
| navigate | Timeline: step one frame / jump to adjacent cut. Wybierz previous-frame, next-frame, previous-cut albo next-cut; Whole setlist jest domyślnie wyłączone. |
| edit_cue | Edit cue name / description from text or variables. Cel: First active cue, Next upcoming cue lub UUID obecny w aktualnym feedbacku; zastępuje nazwę, opis albo oba atomowo. Pusty tekst czyści dane pole. |
| camera_default_title | Set camera default name for newly recorded cues. Wybierz kamerę projektu i tekst/zmienną; pusta wartość przywraca używanie nazwy kamery. |

Nawigacja działa jak strzałki timeline: przewija, zachowuje trwające odtwarzanie wewnętrzne i ARM oraz stosuje wybraną politykę seek. Follow LTC/holdover i REC przełączeń blokują ręczną nawigację. Whole setlist przechodzi między utworami w kolejności widocznej setlisty; domyślny zakres pozostaje w wybranym utworze. Polecenie nie zmienia lokalnego zoomu ani zakresu wyświetlania timeline.

Akcje tekstowe wymagają aktualnej zgody na edycję: projekt jest odblokowany i nie trwa jego otwieranie/zapis; przy ARM potrzebne jest **Allow editing while armed**. Sam REC przełączeń nie zabrania zmiany tekstu, jeśli zgoda pozostaje dostępna. Zaakceptowana zmiana ma jedno Undo, zachowuje czas/kamerę/wyjście i nie przewija ani nie przeładowuje mediów. Save na Macu zachowuje ją w projekcie. Nowy domyślny tytuł dotyczy przyszłych bloków REC, także odcinka jeszcze otwartego przy jego zamknięciu; istniejące bloki zachowują nazwy.

Moduł pobiera UUID projektu, UUID sesji otwartego dokumentu i dokładną oczekiwaną poprzednią treść z aktualnego feedbacku. Zmiana danego pola przez inny edytor, ponowne otwarcie/zastąpienie projektu, usunięcie ujęcia lub nieaktualny feedback odrzuca polecenie, zachowując nowszy tekst. Sprawdź **last_command_error**, poczekaj na aktualny feedback i świadomie naciśnij ponownie. Zmienne są rozwijane przy naciśnięciu; nierozwinięte są odrzucane. Skonfigurowany pusty tekst celowo czyści pole, dlatego sprawdź znaczenie zmiennej przed przypisaniem przycisku.

### Priorytet STOP / DISARM i czas ważności (0.4.1)
Kolejka przechowuje najwyżej **32 polecenia łącznie z aktywnym żądaniem**. Zwykłe polecenia działają kolejno. **STOP i DISARM usuwa wcześniejsze niewysłane zwykłe polecenia**, po czym wykonuje się zaraz po aktywnym HTTP. Zwykłe naciśnięcia zrobione później mogą działać normalnie. Identyczne oczekujące STOP/DISARM współdzielą wynik i nie przedłużają ważności.

Każde niewysłane polecenie ma **TTL 2 s** od naciśnięcia, także podczas rozwijania zmiennych. Brak/nieaktualny feedback natychmiast odrzuca oczekujące zadania i blokuje nowe wysyłanie. Polecenia i rozwijanie zmiennych starego połączenia nie wracają po reconnect; zmiana konfiguracji lub usunięcie połączenia również unieważnia niewysłane zadania.

**Już wysłane żądanie może się zakończyć.** Upływ czasu, brak feedbacku, zmiana konfiguracji ani późniejszy STOP nie cofną jego skutków. Spóźniona odpowiedź nie potwierdza czasu wykonania sprzętowego. `202 Accepted` nadal oznacza przekazanie do aplikacji, a rzeczywisty tally pochodzi z kolejnego feedbacku. Po odrzuceniu/wygaśnięciu sprawdź last_command_error, poczekaj na świeży stan i świadomie naciśnij ponownie.

### Strona Stream Decka do instrukcji
1. Dodaj preset **editing** dla zgody i liczby zaznaczonych ujęć oraz **cue_notes** i **next_cue_notes** dla opisów do odczytu. Są to ID dostarczonych presetów; widoczna treść przycisków korzysta ze zmiennych.
2. Do przycisku przygotowanej instrukcji dodaj **edit_cue**. Wybierz Next upcoming cue, Description i tekst np. „Total sceny, trzymaj do refrenu” albo własną zmienną Companion.
3. Naciśnij raz w projekcie próbnym; sprawdź ujęcie na Macu. W razie potrzeby użyj lokalnego Undo, potem Save.
4. Osobno skonfiguruj **camera_default_title** do nazw REC. Synchronizacja nazw kamer zmienia etykietę kamery, zachowując własny domyślny tytuł nagrania.
5. Dodaj cztery presety **navigate_previous-frame**, **navigate_next-frame**, **navigate_previous-cut**, **navigate_next-cut** do przeglądu jak strzałkami. Najpierw zakończ Follow LTC/REC.

**editing_allowed** jest aktywne, gdy aktualnie wolno zmienić tekst. **project_locked** wskazuje hasło projektu; **cues_selected** jest aktywne przy co najmniej jednym zaznaczonym ujęciu timeline. Offline wyłącza te wskaźniki i czyści ich zmienne. Liczba zaznaczonych dotyczy lokalnej selekcji do edycji, a nie aktywnych kamer ani wyjść. UUID zaznaczenia może należeć do przyszłego ujęcia i nie musi wskazywać aktywnego.

| Nowe zmienne | Znaczenie |
| --- | --- |
| current_cue_notes / next_cue_notes | Pełny opis pierwszego aktywnego / następnego nadchodzącego ujęcia. |
| editing_allowed / project_locked | Aktualna zgoda na edycję / blokada hasłem, 1 albo 0. |
| selected_cue_id / selected_cue_count | UUID głównego zaznaczonego ujęcia / liczba zaznaczonych. |
| project_id / document_session_id | Tożsamość projektu / sesja aktualnie otwartego dokumentu. |
| camera_N_default_shot_name | Własny domyślny tytuł kamery N; pusty oznacza używanie nazwy kamery. |

Przykładowa treść klawisza: `$(kosaedit:next_cue)`, a dalej `$(kosaedit:next_cue_notes)`. Dopasuj `kosaedit` do etykiety połączenia. Zmienne zachowują długie opisy, ale mogą nie zmieścić się na klawiszu fizycznym; do akapitów użyj ekranu operatora, a do instrukcji krótkich osobnych przycisków.

Katalogi nazw i opisów projektu pozostają zarządzane na Macu: **Timeline > Manage shot description lists…** i manager nazw. Kamera może korzystać z kilku list. Limit katalogu opisów wynosi 128 list, 512 wpisów na listę i 4096 znaków / 65 536 bajtów UTF-8 na opis. Podziały wierszy nie tworzą osobnych wpisów; wybór kopiuje cały tekst do notatek. Starsze pliki `.kosaedit` otwierają pustą bibliotekę opisów. Moduł 0.4.1 nie pobiera katalogów ani nie zmienia ich przypisań; przygotuj przyciski tekstowe lub zmienne dla potrzebnych instrukcji.

### Bezpośrednie HTTP: edycja z kontrolą poprzedniej treści
Są to autoryzowane żądania POST `/api/control`. Pobierz aktualne ID projektu/sesji/ujęcia i dokładne oczekiwane teksty ze **świeżego** `GET /api/feedback`; użyj surowego title, także pustego, zamiast wyświetlanej nazwy zastępczej. Zastąp wszystkie wartości przykładowe. Moduł przekazuje ten kontekst automatycznie.

```json
{
  "action": "navigate",
  "direction": "next-cut",
  "wholeSetlist": true
}
```

```json
{
  "action": "edit-cue",
  "projectID": "PROJECT_UUID",
  "documentSessionID": "SESSION_UUID",
  "cueID": "CUE_UUID",
  "title": "Nowa nazwa",
  "expectedTitle": "Dokładna stara nazwa",
  "notes": "Total sceny\nTrzymaj do refrenu",
  "expectedNotes": "Dokładny stary opis"
}
```

Wyślij parę title/expectedTitle, notes/expectedNotes albo obie. Zmiana łączna jest atomowa: niezgodność dowolnego oczekiwanego pola odrzuca całość kodem 409. Dla domyślnego tytułu kamery użyj dokładnego aktualnego **defaultShotTitle** źródła, także pustego:

```json
{
  "action": "camera-default-title",
  "projectID": "PROJECT_UUID",
  "documentSessionID": "SESSION_UUID",
  "sourceID": 4,
  "title": "Przejście perkusji",
  "expectedTitle": ""
}
```

Całe żądanie HTTP ma limit **2 MiB (2 097 152 bajty)**, razem z nagłówkami i zakodowanym JSON; osobny limit nagłówków wynosi **64 KiB (65 536 bajtów)**. Przekroczenie dowolnego z tych limitów zwraca **413**. Każde pole ujęcia dopuszcza 65 536 bajtów UTF-8, a limit żądania mieści poprzednią/nową nazwę i opis ze znakami escapowanymi JSON. Domyślny tytuł kamery ma jeden wiersz i limit 4096 bajtów UTF-8. Akcje nie udostępniają schowka Maca, odblokowania hasła, okien plików, startu WAV ani zarządzania katalogami.

## 5. Uprawnienia wyjść i tryby REC
Przed użyciem przycisków kamer wybierz lokalnie Output control > Control dla odpowiednich tras. Domyślnie udostępnione są Program i Preview M/E 1, a inne M/E i AUX wymagają wyboru. Polecenie do nieudostępnionej trasy zwraca HTTP 409. Allow macro commands domyślnie blokuje makra; włącz je tylko dla przygotowanego projektu, ponieważ mogą zmieniać ustawienia poza wybraną listą tras.

Record changes wybiera trasy do zapisu przełączeń. record-start/record-stop obsługują ten zapis timeline. Nagrywanie pliku MOV z dźwiękiem uruchamia się lokalnie w panelu Capture; API nie wybiera miejsca zapisu pliku na Macu.

GET /api/state zawiera outputs: kind, index (od 1), label, inputID (tekst), managed i record. Brak bieżącego odczytu daje puste inputID; switcherConnected rozróżnia połączenie. captureRecording zawiera phase, seconds, videoFrames i audioFrames. allowMacros pokazuje zgodę projektu. Monitorowanie nie nadaje zgody na sterowanie. Token ani ścieżka lokalnego nagrania nie są udostępniane w tych nowych polach.

### REC może dodać niezmapowane wejście SuperSource
KosaEdit **0.9.10** rozszerza dotychczasowe **record-start / record-stop**. Gdy domknięty odcinek wybranego Program/Preview/AUX przecina utwór, brakujące wejście prawidłowo zgłoszone przez SDK jest automatycznie dodawane jako kamera i przypisywane do nowego ujęcia. SuperSource 1/2 oraz inne zgłoszone wejścia wewnętrzne/fizyczne działają tak samo; BLACK o input ID 0 jest prawidłowe. Kamera pojawia się po domknięciu przez przełączenie, Stop REC lub inne zwykłe zamknięcie odcinka, nie od razu przy starcie REC. Najpierw przygotuj utwory i wybierz lokalnie trasy Record changes.

Pierwszy wolny dodatni numer kamery projektu zachowuje rzeczywiste input ID miksera. Kolejne odcinki/wyjścia współdzielą mapowanie; wcześniejsze nazwy i domyślne tytuły REC pozostają. Save/odzyskiwanie zachowuje kamerę wraz z ujęciem, z jednym Undo dla przyjętego odcinka. Nieznane wejście SDK i zakres poza utworami nie tworzą pustych kamer. Zapis dotyczy wyboru **złożonego wyjścia SuperSource**, bez pozycji jego pól i animacji keyera; nie konfiguruje sprzętu.

Dotychczasowe `sources`, feedback nazw kamer wyjść i lista kamer operatora uwzględniają nowe kamery przy następnej publikacji. Rejestrowanie nowych wejść korzysta z dotychczasowych akcji i feedbacku; w bieżącym wydaniu **moduł 0.4.1 / API 0.7 / Feedback 1** dodatkowo rozszerza pracę z opisami. Moduł generuje presety Program tylko dla **pierwszych 40 źródeł projektu**. Dla kolejnego skonfiguruj ręcznie Route camera i Camera currently on output, używając **ID kamery projektu** oraz właściwej trasy/indeksu. Nie wpisuj fizycznego input ID SuperSource jako argumentu kamery. Dotychczasowa akcja numeryczna obsługuje wyższe ID.

Przykład: po 40 zmapowanych kamerach nagranie SuperSource może dodać CAM 41. Wpisz camera=41 w akcji i feedbacku oraz sprawdź lokalnie rzeczywiste wejście/wyjście. Synchronizacja nazw nadal dopuszcza 40 zmapowanych wpisów na żądanie, a nie 40 kamer w całym projekcie. Nazwy nowych kamer pochodzą z prawidłowej długiej/krótkiej nazwy SDK, z Input <input ID> jako zastępczą; nazwę, tytuł REC i katalogi można później edytować na Macu. Dostępność i czas sprzętu wymagają weryfikacji na próbie.

## 6. Komendy automatyki i kamer
Przykłady to treści JSON dla POST `/api/control`. `argument` dla kamery oznacza ID kamery w KosaEdit; może różnić się od fizycznego ID wejścia miksera. Publiczne indeksy wyjść i pozycje setlisty zaczynają się od **1**, indeksy makr od **0**.

| Przycisk | Body |
| --- | --- |
| Uzbrojenie automatyki | `{"action":"arm"}` |
| Rozbrojenie automatyki | `{"action":"disarm"}` |
| Wznowienie wstrzymanej automatyki | `{"action":"resume"}` |
| Uruchomienie zegara wewnętrznego | `{"action":"play"}` |
| Zatrzymanie zegara i zapisu próby | `{"action":"stop"}` |
| Kamera 4 na Program M/E 1 | `{"action":"camera","argument":4}` |
| Kamera 4 na Program M/E 2 | `{"action":"camera","argument":4,"route":"program","index":2}` |
| Kamera 4 na Preview M/E 1 | `{"action":"camera","argument":4,"route":"preview","index":1}` |
| Kamera 4 na AUX 2 | `{"action":"camera","argument":4,"route":"aux","index":2}` |
| Makro 1 według numeracji interfejsu ATEM | `{"action":"macro","argument":0}` |

## 7. Utwory, nawigacja, LTC i zapis przełączeń
| Przycisk | Body |
| --- | --- |
| Następny / poprzedni utwór | `{"action":"next"}` / `{"action":"previous"}` |
| Wybór drugiego utworu | `{"action":"select-song","argument":2}` |
| Wybór trwałego ID utworu | `{"action":"select-song","songID":"UUID_Z_ENDPOINTU_STATE"}` |
| Skok do absolutnej klatki | `{"action":"seek","frame":90000}` |
| Skok do absolutnego timecode | `{"action":"seek","timecode":"01:00:00:00"}` |
| Następny / poprzedni znacznik utworu | `{"action":"next-marker"}` / `{"action":"previous-marker"}` |
| Start / stop zapisu próby | `{"action":"record-start"}` / `{"action":"record-stop"}` |
| Podążanie za LTC / zatrzymanie tego zegara | `{"action":"ltc-start"}` / `{"action":"ltc-stop"}` |

Timecode używa liczby klatek ustawionej w projekcie; dla drop-frame użyj `;`. Start LTC uruchamia podążanie za dekoderem z urządzeniem i kanałem wybranym w KosaEdit. Stop LTC zatrzymuje podążanie i rozbraja automatykę; odbiór sygnału pozostaje aktywny, więc operator nadal widzi przychodzący LTC. Nagrywanie zapisuje trasy Program/Preview/AUX wybrane w Output control do zakresów utworów; start REC rozbraja automatykę. Polecenia start/stop są jawne: wielokrotne naciśnięcie nie przełącza przypadkowo tych stanów.

Ręczna zmiana kamery ma taką samą politykę przejęcia jak polecenie w KosaEdit. ARM jest wymagane do automatycznego wykonywania timeline; zamierzone ręczne cięcia są dostępne również po rozbrojeniu automatyki. Program, Preview i AUX są osobnymi trasami. Nieobsługiwane wyjścia miksera, nieistniejące kamery, błędne utwory i timecode zostają odrzucone.

## 8. Shuttle, media i wybór kamery
**J/K/L timeline transport** używa tej samej logiki co klawiatura: 1x, 1,25x, 1,5x, 2x, 3x, 4x, 6x i 8x. Przeciwny klawisz najpierw zmniejsza szybkość o jeden krok w obecnym kierunku; przy 1x zmienia kierunek. K pauzuje z zachowaniem ARM. Follow LTC, holdover i REC przełączeń nadal blokują te działania.

Poniższe treści wysyłasz przez POST `/api/control` z tym samym tokenem. UUID i UID zastąp wartościami z feedbacku albo listy urządzeń; nie wpisuj placeholderów dosłownie.

| Funkcja | Body |
| --- | --- |
| J / K / L | `{"action":"shuttle","key":"j"}`; key także k lub l |
| Szybkość i kierunek bez startu | `{"action":"playback-speed","speed":-4}` |
| Ujęcie według UUID | `{"action":"seek-cue","cueID":"CUE_UUID"}` |
| Marker według UUID | `{"action":"seek-marker","markerID":"MARKER_UUID"}` |
| Jedna nazwa kamery | `{"action":"rename-camera","sourceID":4,"name":"Drums"}` |
| Aktualny wybór kamery | `{"action":"choose-camera","requestID":"UUID","sourceID":4}` |
| Jawne wyciszenie | `{"action":"audio-mute","muted":true}` |
| Głośność 75% | `{"action":"audio-volume","volume":0.75}` |
| Wyjście audio | `{"action":"audio-output","uid":"OUTPUT_UID"}`; pusty UID wybiera System default |
| Domknięcie capture REC | `{"action":"capture-record-stop"}` |

Set timeline speed / direction przyjmuje szybkość ze znakiem o module 0,25-8 i nie uruchamia pauzy; do pauzy użyj K, nie speed 0. Wybór kamery wymaga aktywnego requestID i jednej z jego dwóch kamer. Moduł odczytuje bieżące pytanie; stara odpowiedź jest odrzucana. Lista wyjść audio pochodzi z Maca. Start zapisu A/V i wybór pliku pozostają lokalne; zdalny Stop domyka już działający zapis.

Polecenie zbiorcze nazw jest **wyłącznie POST** i atomowe:

```json
{"action":"sync-camera-names","names":[
  {"sourceID":1,"name":"Wide"},
  {"sourceID":2,"name":"Close"}
]}
```

## 9. Generic HTTP, stan i odpowiedzi
1. W KosaEdit otwórz Ustawienia → Sterowanie sieciowe. Wybierz port HTTP, skopiuj **Companion control token / Token sterowania Companion** i uruchom serwer.
2. W Companion dodaj Generic HTTP Requests. Ustaw Base URL na `http://IP_MACA:8088`, używając właściwego adresu Maca i wybranego portu.
3. Dodaj do przycisku akcję POST: URI `/api/control`, Content Type `application/json`.
4. W Header wpisz `{"Authorization":"Bearer REPLACE_WITH_PROJECT_TOKEN"}`. Zastąp placeholder tokenem z KosaEdit.
5. Wklej do Body jedno polecenie z tabeli. Opcjonalnie zapisz status odpowiedzi w zmiennej własnej.

Moduł obsługuje nagłówki, JSON i zmienne odpowiedzi. Rozmieszczenie pól może zależeć od zainstalowanej wersji modułu Companion. Oficjalna pomoc modułu Generic HTTP: https://github.com/bitfocus/companion-module-generic-http/blob/master/companion/HELP.md

### Status odpowiedzi i stan
| HTTP | Znaczenie |
| --- | --- |
| 200 | Zwrócono stan, możliwości API lub stronę operatora |
| 202 | Polecenie zweryfikowano i przekazano do wykonania |
| 400 | Błędna akcja, argumenty lub odwołanie do projektu |
| 401 | Brak tokenu, token unieważniony, niejednoznaczny lub błędny |
| 403 | Token podglądu użyty do sterowania lub feedbacku Companion |
| 405 | Niewłaściwa metoda HTTP |
| 409 | Stan aplikacji, sesja dokumentu lub oczekiwany tekst blokuje operację |
| 413 | Całe żądanie przekracza 2 MiB albo nagłówki przekraczają 64 KiB |
| 415 | POST nie używa `application/json` |
| 503 | Brak obsługi poleceń w aplikacji |

`202` **nie potwierdza fizycznego przełączenia miksera**. Odczytaj później `/api/state`, aby sprawdzić automatykę, zegar, nagrywanie i rzeczywiste wyjścia. Odrzucone polecenia zwracają JSON z `accepted:false` i komunikatem `error`. Nieznane pola, dwuznaczne cele, brak wymaganych argumentów, ID kamery typu boolean i indeksy ułamkowe są odrzucane.

Użyj akcji Generic HTTP GET dla `/api/state` z tym samym nagłówkiem Authorization. Stan zawiera `timecode`, `receivedTimecode`, `clock`, `automation`, `running`, `recording`, `ltcMonitoring`, `ltcSignalPresent`, `sceneID`, `setlist`, `sources`, `markers` i `cues`. Kamera udostępnia `routesUsed` ze stanu miksera oraz `plannedRoutes` z aktywnych ujęć. Znaczniki zawierają absolutne `frame`, `timecode`, `title` i odliczanie `remaining`. Stan publikowany jest około pięciu razy na sekundę; służy operatorom, nie wyzwalaniu realizacji z dokładnością jednej klatki.

`GET /api/capabilities` zwraca wersję API, listę akcji i dozwolone pola. Przykłady znajdują się w `docs/companion-actions.json`. To zestaw receptur poleceń, **nie plik importu Companion**. Zawiera tylko placeholdery i można dopasować go do własnych stron przycisków.

## 10. Konfiguracja widoku na tablecie
Po lokalnej zmianie kolejności setlisty sprawdź przyciski wybierające numer pozycji utworu. Ten sam indeks może wskazywać inną piosenkę. Użyj `select-song` z `songID`, gdy przycisk ma zachować konkretny utwór; kopia utworu otrzymuje nowe ID. Eksport Workspace i preferencji nie zawiera tokenu serwera ani konfiguracji połączenia Companion; pełny `.kosaedit` zachowuje token i porty. Po otwarciu projektu uruchom serwer i sprawdź zgodność tych wartości z połączeniem Companion. Nowy projekt otrzymuje nowy token.

Otwórz link operatora z KosaEdit na tablecie lub innym komputerze w tej samej sieci LAN. Zwykły widok jest przeznaczony dla **jednej kamery**: duży regulowany timecode, jej aktualne i planowane wyjścia, własne instrukcje ujęć oraz znaczniki utworu. Nie pokazuje banku pozostałych kamer ani wspólnych ARM/LTC. `&camera=2` wybiera CAM 2. Dostępne są języki polski i angielski. Linki operatora/reżysera są tylko do podglądu także po stronie serwera. Dopisanie `&control=1` nie daje sterowania; `/api/control` i `/api/feedback` zwracają HTTP 403. Dopiero token Companion lub włączony dawny token sterowania obsłuży dodatkowe przyciski strony z `&control=1`.

Szybka zmiana nazwy kamery w KosaEdit zachowuje jej ID i wejście. Zmienne nazw oraz opisy presetów korzystają z aktualnego feedbacku; istniejące akcje wskazujące ID nadal kierują na tę samą kamerę. Po zmianie nazwy sprawdź własne podpisy wpisane ręcznie na przyciskach.

### Nowe lokalne narzędzia edycji i mediów
KosaEdit 0.12.0 dodaje licznik **zaznaczone · ukryte · utwory** i **Selection > Show selected / Remove hidden from selection**. Show selected odkrywa zakres widoku bez seek, a usunięcie ukrytego członkostwa nigdy nie kasuje ujęć. Istniejące selected_cue_count w Companion nadal oznacza zaznaczenie Maca, także ukrytych elementów.

Mapa **Custom timeline shortcuts** konfiguruje 36 akcji z kontrolą konfliktów/zarezerwowanych klawiszy, Default/Reset i importem/eksportem preferencji. Akcje Companion wywołują logiczne operacje, więc zmiana klawiatury Maca nie wymaga zmiany przycisków Stream Deck. Pola tekstowe zachowują zwykłą klawiaturę.

**Match video to whole setlist…** odczytuje ścieżkę jednego koncertu dla kilku referencji utworów, wymaga podglądu każdej propozycji i stosuje przyjętą grupę w jednym Undo. TC/audio utworów pozostają bez zmian. Zbieranie mediów ma Cancel oraz postęp plików/bajtów, a odczyt projektu przy starcie/odzyskiwaniu działa w tle. To narzędzia lokalne; moduł 0.4.1 nie dodaje akcji zbiorczego dopasowania, kopiowania mediów ani mapowania klawiatury.

### Instrukcje kamery albo pełna kolejka
W **Ustawienia > Widoki operatora i realizatora > Operator** wybierz **Wybrana kamera** dla jej instrukcji albo **Wszystkie nadchodzące kamery** dla pełnej kolejki różnych kamer. Ustaw kolejność/widoczność sekcji, tekst (80-200%), liczbę kart (1-100) i pola nazwy, opisu, wyjścia, początku TC oraz odliczania. Zapisz projekt; tablet stosuje jego układ operatora. Status techniczny jest domyślnie ukryty, a bank statusów wszystkich kamer pozostaje pominięty.

Wybór kamery i `camera=2` ustawiają jej tożsamość/kafelki wyjść; tryb wszystkich kamer nadal pokazuje pełną kolejkę instrukcji. Realizator ma osobne ustawienia natywnego timeline i sekcji. Układ i uprawnienia fizycznych wyjść są osobne. Link konkretnej kamery dodatkowo filtruje sources/cues na serwerze i wymusza zakres mimo zmian camera/view w adresie.

### Pasek odliczania w widoku operatora
W **Preferences > Operator and director views > Operator > Cue card fields** ustaw **Cue countdown progress bar** i **Progress look-ahead · seconds**: 1-120 s, domyślnie 15 s. Widoczność jest niezależna od liczbowego Countdown. Ustawienia zapisują się z projektem i obejmują natywny ekran oraz tablet, dla jednej kamery i All upcoming cameras.

Przyszłe ujęcie napełnia pasek na zielono; aktywne pokazuje pełny czerwony pasek NOW. To przygotowanie do początku, nie licznik długości shota ani feedback fizycznego Program. Pauza zatrzymuje postęp, a brak aktualnego stanu sieciowego przerywa animację i przygasza karty. W rich state **monitorViews.operator** pola **showCueProgress** i **cueProgressWindowSeconds** są dodatkowymi ustawieniami prezentacji; nie wymagają osobnych komend API ani zmiennych Stream Decka.

## 11. Komunikaty OSC
W Companion użyj Generic OSC z adresem Maca i portem UDP KosaEdit (domyślnie `9000`). Wybierz wiadomość z wieloma argumentami: pierwszy to **token jako string**, drugi to **integer**, wyłącznie gdy jest wymagany. Oficjalna pomoc modułu Generic OSC: https://github.com/bitfocus/companion-module-generic-osc/blob/master/companion/HELP.md

| Adres | Argumenty |
| --- | --- |
| `/kosa/arm`, `/kosa/disarm`, `/kosa/resume`, `/kosa/play`, `/kosa/stop`, `/kosa/next` | token string; typy OSC `,s` |
| `/kosa/camera` | token string, ID kamery integer; typy `,si` |
| `/kosa/macro` | token string, indeks makra od zera integer; typy `,si` |

OSC kieruje kamerę na Program M/E 1. Dla wyboru wyjścia, nagrywania/LTC, skoków i trwałych ID utworów użyj HTTP JSON. KosaEdit przyjmuje pojedyncze wiadomości OSC; bundles i argumenty float nie są obsługiwane. OSC nie potwierdza dostarczenia, dlatego sprawdzaj stan HTTP. Zachowano autoryzowane sterowanie GET, np. `/api/control?action=camera&argument=4&token=...`; zalecamy POST, które oddziela argumenty polecenia od URL.

## 12. Odbiór rzeczywistego zestawu
Utwórz prywatny projekt próbny, włącz Rehearsal outputs i sprawdź wszystkie przyciski. Zweryfikuj etykiety wyjść oraz przejęcie/wznowienie; sprawdź nieprawidłowy token i nieistniejącą kamerę. Następnie powtórz próbę z docelowym ATEM-em, nagrywając Program. Zweryfikuj utratę/powrót LTC, ręczne przejęcie, odłączenie Companion/Maca i powrót widoku operatora. Lokalne testy API nie potwierdzają niezawodności Wi-Fi, opóźnień ATEM-a ani dokładności jednej klatki. Serwer działa w LAN przez HTTP; ta wersja nie udostępnia hostingu internetowego ani TLS.

### Protokół odbioru rzeczywistej instalacji
Użyj kopii projektu i zapisz wersje KosaEdit/Companion, model/firmware miksera, fps, generator, wejście/kanał audio oraz sieć. Każdy scenariusz oznacz Zaliczone, Niezaliczone, Niewykonane lub Nie dotyczy, z wynikiem obserwacji.

| Scenariusz | Oczekiwane potwierdzenie |
| --- | --- |
| Poprawny i błędny token | Świeży autoryzowany feedback; zły token daje 401 i nie zmienia realizacji. |
| Program, Preview i AUX | Właściwe źródło na fizycznej trasie; akcja i feedback mają ten sam numer wyjścia liczony od 1. |
| Wyjście tylko monitorowane | Odrzucona komenda i czytelny last_command_error; monitoring pozostaje dostępny. |
| ARM, DISARM, K i RESUME | Stan odpowiada Macowi; K zachowuje ARM, DISARM blokuje przyszłą automatykę. |
| Monitor i Follow LTC | Odbierany TC widać przy zegarze niezależnym; Follow prowadzi zegar i blokuje ręczne shuttle do zatrzymania. |
| Sync nazw i blokada | Nazwy zapisują się razem z jednym Undo; import przy blokadzie jest odrzucony bez zmian częściowych. |
| Zapis próby i MOV | Wybrane trasy tworzą ujęcia; oddzielne nagrywanie A/V daje sfinalizowany odtwarzalny plik. |
| Utrata połączenia i powrót | OFFLINE czyści nieaktualne wskazania; reconnect nie ponawia komend z kolejki ani odrzuconych. |
| Tablet: kamera i pełna kolejka | Projektowa kolejność/pola działają; jeden operator i wszystkie kamery pokazują właściwe instrukcje. |

Dokładność czasową sprawdź przez wspólny zapis fizycznego Program i LTC oraz pomiar planowanych i rzeczywistych przełączeń. HTTP 202, zielone połączenie i zaliczony test programu nie potwierdzają fizycznej klatki. Zachowaj kopię projektu, stronę przycisków i zapisy prób razem z protokołem.

## 13. Konfiguracja, blokada i diagnostyka
### Blokada projektu i filtr kafelków
Hasło edycji projektu jest niezależne od tokenu LAN. Zablokowany projekt nadal prowadzi zegar, steruje mikserem i publikuje feedback. Import nazw kamer oraz record-start przełączeń zgłaszają błąd bieżącego stanu do lokalnego odblokowania. API nie ma komendy odblokowania hasłem i nie wysyła danych jego weryfikacji.

Wirtualna konfiguracja projektu obejmuje 1-4 M/E i 0-64 AUX. Przyciski tras spoza tej konfiguracji są odrzucane, nawet jeśli stare uprawnienie lub ujęcie nadal je wskazuje. Fizyczny sprzęt korzysta z odczytanej liczby wyjść. **Widoczne wyjścia** w statusie zmieniają tylko lokalne kafelki; nie ograniczają feedbacku API, zgody sterowania ani zapisu przełączeń.

### Stan i feedback mają różne schematy
| Endpoint | Przeznaczenie |
| --- | --- |
| GET /api/capabilities | Wersja API, akcje/pola, numeracja wyjść od 1 i makr od 0. |
| GET /api/state | Pełny stan operatora; typy wyjść Program, Preview, AUX. W 0.9.0 ma dodatkowe monitorViews i projectLocked. |
| GET /api/feedback | Kompaktowy schemat 1 niezależny od języka; typy program, preview, aux oraz cameraID/cameraName. Używany przez moduł Companion. |
| POST /api/control | Zwalidowana komenda operatora z tym samym tokenem Bearer. |

`monitorViews` opisuje zakres operatora/realizatora, kolejność identyfikatorów sekcji, ukryte sekcje, tekst/wysokość toru, liczbę kart i pola ujęć. `projectLocked` sygnalizuje blokadę edycji w pełnym stanie. Moduł 0.4.1 udostępnia feedback project_locked i editing_allowed. Odblokowanie hasła pozostaje lokalne; weryfikator hasła nie jest przesyłany. Stan capture nadal zawiera phase, seconds, videoFrames i audioFrames; kodek i diagnostyka dysku są widoczne na Macu.

### Strona Stream Decka z czytelnym potwierdzeniem
1. Oddziel API available/OFFLINE od połączenia miksera. Dodaj bursztynowe Rehearsal outputs, aby rozpoznawać potwierdzenie wirtualne.
2. Pozostaw osobne ARM, DISARM i RESUME. Korzystaj z otrzymanego feedbacku zamiast lokalnego przełącznika stanu.
3. Przygotuj kamery dla właściwego Program, Preview i AUX. Trasa akcji musi być identyczna z trasą feedbacku; sprawdź lokalną zgodę Output control.
4. Dodaj J/K/L i zmienne bieżącego/następnego ujęcia do prób. Follow LTC i REC przełączeń celowo blokują ręczny shuttle.
5. Osobne REC start/stop i LTC start/stop ograniczają pomyłki przełączników. Start nagrywania A/V pozostaje na Macu.
6. Dodaj ręczne Sync nazw kamer. Najpierw sprawdź mapę z tekstem, potem prawdziwymi zmiennymi ATEM. Zapisz import w KosaEdit.

[note:Reakcja na utratę feedbacku|OFFLINE oznacza brak wiarygodnego stanu. Nie zakładaj DISARM, wykonanego cięcia ani zakończenia nagrywania. Sprawdź Maca lokalnie; po powrocie sieci komendy nie są ponawiane ani odtwarzane.]

### Mapa MIDI
Włącz MIDI lokalnie w ustawieniach sieci. Program podłącza dostępne źródła i publikuje KosaEdit Input. Note-on na dowolnym kanale z dodatnią velocity korzysta ze stałej mapy; zerowa velocity/note-off nie wykonuje akcji.

| Nuty | Działanie |
| --- | --- |
| 0-39 | Kamery 1-40, ręczne CUT Program M/E 1. |
| 60 / 61 | ARM / DISARM. |
| 62 / 63 | Play / Stop. |
| 64 / 65 | Resume / Następny utwór. |

MIDI i OSC zachowują lokalne uprawnienia oraz politykę przejęcia. Nie udostępniają wszystkich akcji JSON, wyboru trasy ani edytora własnej mapy. Do pełniejszego sterowania używaj modułu HTTP Companion.

### Diagnoza przycisku bez zmiany realizacji
| Objaw | Sprawdzenie |
| --- | --- |
| Połączenie pozostaje OFFLINE | Running serwera KosaEdit, adres/port/token Maca, firewall i zgodność podsieci. |
| ARM jest błędnie pokazany po rozłączeniu | Usuń sprzeczny własny feedback i zachowaj override OFFLINE. Nieaktualna publikacja jest celowo unieważniana. |
| Przycisk kamery odrzucony | ID projektu, rzeczywista liczba wyjść, zgoda sterowania i połączenie; sprawdź last_command_error. |
| Import nazw nie działa | Prawdziwa zmienna, niepusty rozwiązany tekst, istniejące ID, limit 256 znaków i odblokowany projekt. |
| J/K/L nie reaguje | Follow LTC/holdover albo REC przełączeń; zobacz clock i recording. |
| Po zmianie kolejności wybiera inny utwór | Zastąp pozycję stabilnym songID przez HTTP albo UUID ujęcia/markera. |
| REC zmienia timeline zamiast MOV | record-start/stop to zapis przełączeń; capture-record-stop kończy już aktywny MOV. |

Na prywatnym projekcie próbnym przećwicz komendy, błędne tokeny, brak zgody na wyjście i zanik sieci. Następnie sprawdź fizyczny Stream Deck, Ethernet, ATEM i LTC z zapisem Program. Regresje oprogramowania nie certyfikują tych urządzeń.


[page]
## 14. Ulubione opisy i szybkie opisywanie
### Przygotowanie ulubionych w projekcie
Otwórz **Timeline > Shot description workspace…**, wybierz **Favorites** i dodaj nazwę, pełny opis, przypisanie do kamer oraz opcjonalny slot skrótu 1-9. Zapisz okno, następnie projekt. UUID ulubionych, treść, przypisania, sloty, frazy kreatora, ostatnie opisy i flagi przeglądu są częścią `.kosaedit`. Ulubiony dla wszystkich kamer nie może współdzielić slotu z innym mającym zastosowanie; ten sam slot może służyć osobnym kamerom. Zmiana przypisania nie przepisuje wcześniejszych ujęć.

Companion 0.4.1 odbiera podsumowania ulubionych: UUID, etykietę, slot i zakres kamer. Nie pobiera cyklicznie pełnych opisów szablonów ani katalogów fraz. Na Macu dane są buforowane według rewizji projektu; klatki zegara i cięcia miksera nie przebudowują kolejki opisów ani indeksu ulubionych. Osobno publikowany jest opis zaznaczonego ujęcia, również poza oknem nadchodzących ujęć.

### Siedem lokalnych narzędzi opisywania
Okno na Macu łączy wszystkie siedem sposobów pracy. **Cmd+Shift+D** otwiera przy zaznaczonym ujęciu paletę dopasowaną do kamery: szukaj w przypisanych listach, ulubionych i ostatnich opisach, wybieraj strzałkami góra/dół i zatwierdzaj Enterem. Przy trwającym wyszukiwaniu zaczekaj na wyniki zgodne z zapytaniem; ręczny tekst pozostaje dostępny. Lupa w edytorze ujęcia zmienia jego lokalny szkic.

**Cmd+Shift+E** otwiera okno opisów. **Describe consecutive shots** zapisuje Enterem i ustawia kursor w następnym opisie; Shift+Enter dodaje wiersz. **Batch edit** przypisuje włączone pola nazwy/opisu do zapamiętanego zaznaczenia w jednym Undo, z opcją **Select this camera in song**. **Description composer** tworzy zwykły edytowalny tekst z **Subject → Shot size → Movement → Additional notes**, czyli obiektu, planu, ruchu i dodatkowych uwag. Banki fraz można edytować i zapisywać w projekcie.

**Favorites** przypisuje zakres kamer i sloty; domyślne **Cmd+Control+1–9** stosuje właściwy zapisany ulubiony. **Cmd+Shift+P** kopiuje wcześniejsze opisane ujęcie tej kamery w utworze. **Shots to describe** filtruje brak opisów, robocze nazwy i flagi przeglądu, z wyborem poprzedniej/następnej pozycji i postępem. Poszczególne klawisze timeline/opisów/ulubionych i włączenie skrótów opisów ustawisz w **Preferences > Keyboard shortcuts**; aktywuj klawiaturę timeline, a podczas pisania pozostaw sterowanie polom tekstowym. Companion uzupełnia lokalne narzędzia przyciskami ulubionych, kopiowania, przeglądu i kolejki. Zmiany wielu ujęć wykonuj lokalną edycją grupową; Companion wskazuje jedno główne zaznaczone ujęcie.

### Strona Stream Decka do opisywania
1. Zaimportuj `companion-module-kosaedit-control-0.4.1.tgz` i połącz z KosaEdit 0.11.0/API 0.7.
2. Przeciągnij presety **DESC 1** do **DESC 9**. Zaznacz ujęcie na timeline Maca. Etykieta przycisku pokazuje ulubiony opis przypisany do tej kamery i slotu.
3. Naciśnij ulubiony. Zastępuje opis **tylko głównego zaznaczonego ujęcia**, zachowuje kamerę/czas/trasę, usuwa flagę przeglądu i tworzy jeden Undo razem z aktualizacją historii ostatnich opisów.
4. Dodaj **COPY PREV DESCRIPTION**, **REVIEW**, **REVIEW DONE**, **DESCRIBE NEXT**, **DESCRIBE PREV** i wskaźnik ukończenia.
5. **DESCRIBE NEXT/PREV** zmienia wyłącznie zaznaczenie w kolejce całego projektu. Nie przewija zegara, nie zmienia odtwarzanego utworu, nie przeładowuje mediów i nie steruje mikserem. Wybór działa także przy Follow LTC i ARM; zmiana tekstu/flagi nadal wymaga uprawnień edycji.

Kolejka uwzględnia brak opisu, roboczą/domyślną nazwę i jawną flagę przeglądu. Ukończenie oznacza udział wszystkich ujęć projektu bez żadnego z tych powodów. Ujęcie może pozostać w kolejce po wpisaniu opisu, jeżeli ma nadal roboczą nazwę lub flagę. Nawigacja zatrzymuje się na krańcach. Kopiowanie poprzedniego używa najbliższego ściśle wcześniejszego **opisanego** ujęcia tej samej kamery **w tym samym utworze**, niezależnie od wyjścia. Puste wcześniejsze opisy są pomijane; brak wcześniejszego opisanego ujęcia daje informację o braku treści.

### Akcje i feedback
| ID akcji | Opcje i działanie |
| --- | --- |
| description_favorite | Główne zaznaczone, pierwsze aktywne, następne nadchodzące lub UUID z feedbacku; ulubiony przez slot kamery 1-9 albo stabilny UUID. Wymagane przypisanie do kamery. |
| description_previous | Takie same cele; kopiuje najbliższy wcześniejszy niepusty opis tej kamery w utworze. |
| description_review | Takie same cele; jawnie ustawia lub usuwa flagę przeglądu. |
| description_queue | Następne/poprzednie ujęcie do opisania w całym projekcie; tylko zaznaczenie. |

Feedback dostępności ulubionego to **description_favorite_available**, ze slotem 1-9. Uwzględnia główną zaznaczoną kamerę i lokalne uprawnienie edycji. **selected_description_review** wskazuje jej jawną flagę; **description_queue_pending** oznacza pozostałe pozycje kolejki. OFFLINE czyści wskazania. Obok warto umieścić dotychczasowe **editing_allowed**, **project_locked** i **cues_selected**.

| Zmienna | Znaczenie |
| --- | --- |
| description_favorite_N_name / description_favorite_N_id | Etykieta/UUID ulubionego właściwego dla zaznaczonej kamery; N od 1 do 9. |
| selected_cue_notes / selected_cue_camera / selected_cue_review | Opis, ID kamery i jawna flaga przeglądu 1/0 głównego zaznaczenia. |
| description_queue_remaining / total / completed | Pełne ID to description_queue_remaining, description_queue_total i description_queue_completed. Liczniki całego projektu. |
| description_queue_progress | Całkowity procent ukończenia, 0-100. |

Przykładowy tekst przycisku: `DESC 1`, a poniżej `$(kosaedit:description_favorite_1_name)`. Postęp może pokazywać `$(kosaedit:description_queue_completed)/$(kosaedit:description_queue_total)`. Zastąp `kosaedit` etykietą swojego połączenia.

### Bezpośrednie HTTP i równoczesna edycja
Wszystkie cztery nowe akcje korzystają z autoryzowanego **POST /api/control**. Każde żądanie zawiera `projectID` i `documentSessionID` z aktualnego feedbacku. `apply-description-favorite` dodatkowo wymaga `cueID`, `favoriteID` i `expectedNotes`; `copy-previous-description` wymaga `cueID` i `expectedNotes`. `description-review` wymaga `cueID` oraz wartości boolean `review` i `expectedReview`. `description-queue` wymaga `direction` (`next` lub `previous`) i `expectedSelectedCueID` jako UUID albo JSON null przy braku zaznaczenia.

Przed wykonaniem program porównuje otwarty dokument oraz aktualną treść/flagę/zaznaczenie. HTTP 409 wymaga odświeżenia i sprawdzenia ujęcia; polecenia nie są samoczynnie ponawiane. Błędne przypisanie kamery lub brak ulubionego jest odrzucany. Edycja tekstu/flagi zachowuje lokalną blokadę hasłem, zasady edycji przy ARM i blokadę zajętego dokumentu. Akcje nie otwierają okien plików, schowka ani odblokowania i nie importują mediów. Obowiązują dotychczasowe limity żądania 2 MiB i nagłówka 64 KiB.

Brak działania ulubionego zwykle oznacza brak przypisania tego slotu do zaznaczonej kamery, zmianę głównego zaznaczenia, nieaktualny feedback albo blokadę edycji. Sprawdź **last_command_error**, **editing_allowed** i zaznaczenie na Macu przed kolejnym naciśnięciem. Presety edytują jedno ujęcie; świadomą zmianę wielu wykonuj lokalnym edytorem grupowym.

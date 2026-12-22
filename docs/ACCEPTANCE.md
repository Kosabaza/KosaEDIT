# KosaEdit — plan odbioru w pracy

Ten dokument jest planem testów, nie protokołem ich zaliczenia. Sprzęt użytkownika nie został jeszcze wykorzystany do udokumentowanego odbioru. Wyniki kompilacji i testów programowych zapisuje się osobno; nie potwierdzają one opóźnienia fizycznego Programu, zachowania firmware ani stabilności całego koncertu.

## Protokół każdej sesji

| Pole | Wartość do zapisania przed próbą |
| --- | --- |
| Data, operator, projekt | Nazwa pliku i wersja źródeł/build aplikacji |
| Mac | Model Apple Silicon, macOS, rozdzielczość i liczba ekranów |
| Mikser | Dokładny Constellation 4K, firmware, ATEM SDK, tryb obrazu, dostępne M/E i AUX |
| Sieć | Adresy, sposób połączenia, model switcha, osobna sieć sterowania albo współdzielona |
| LTC | Generator, fps, DF/NDF, wyjście, kabel i poziom |
| Audio | Wariant SSL 2+, wejście/kanał, częstotliwość próbkowania, poziom odczytany w aplikacji |
| Capture | UltraStudio Recorder 3G, Desktop Video, SDI/HDMI i format wyjścia miksera |
| Sterowanie | Tablet/przeglądarka, Companion/Stream Deck, urządzenie lub źródło MIDI, porty HTTP/OSC |
| Polityki | Takeover, seek, relock, gap, reconnect, blokada edycji, timeout/limit holdover, offset |

Każdy przypadek otrzymuje: **nie wykonano / zaliczono / niezaliczono / nie dotyczy**, opis wyniku i odsyłacz do logu/nagrania. Awaria powinna mieć zapisany adres LTC oraz stan Program/Preview/AUX. Nie wpisujemy „zaliczono” tylko dlatego, że przycisk działa w symulacji.

## Przygotowanie stanowiska

1. Wczytać kopię projektu testowego, uruchomić tryb próby i pozostawić automatykę rozbrojoną.
2. Połączyć Mac i ATEM Ethernetem, odczytać nazwę modelu i możliwości. Zmapować 10 źródeł na rzeczywiste wejścia, dodać BLACK, źródło graficzne i playback.
3. Podłączyć generator LTC do wybranego wejścia liniowego SSL 2+. Sprawdzić kanał, fps i poziom w aplikacji. LTC nie powinien trafić do użytkowego miksu dźwięku.
4. Dla pomiaru końcowego nagrać fizyczny Program oraz równocześnie LTC z generatora. Widok multiview z komputera jest pomocniczy; jego opóźnienie nie jest miarą chwili przełączenia Programu.
5. Podłączyć multiview albo Program w formacie obsługiwanym przez UltraStudio Recorder 3G. Gdy mikser pracuje w 4K, wybrać obsługiwane wyjście/downconversion do 3G/HD, zamiast zakładać przechwycenie 4K przez tę kartę.
6. Pierwsze próby wykonać na wyjściach testowych poza emisją. Odbiór programu przed koncertem kończy się świadomym uzbrojeniem po sprawdzeniu mapowania i zasad przejęcia.

## Projekt próbny

Podstawowy wariant: 25 fps, scena zaczynająca się od `01:00:00:00`, długość 60 sekund. Kolejny wariant obejmuje drugi utwór z innym zakresem LTC, a jeszcze kolejny — dwa utwory z tym samym zakresem do ręcznego wyboru.

| Trasa | Przykładowe ujęcia |
| --- | --- |
| Program M/E 1 | CAM 1 00–05 s CUT; CAM 2 05–10 s CUT; CAM 3 10–15 s MIX 25 klatek; przerwa 15–20 s; CAM 1 20–30 s CUT |
| Preview M/E 1 | CAM 4 02–12 s CUT; CAM 5 12–22 s CUT |
| Program M/E 2, jeśli dostępny | CAM 7 00–10 s CUT; CAM 8 10–20 s CUT |
| AUX 1 | CAM 5 00–20 s CUT; CAM 6 20–40 s CUT |
| Dalsze źródła | CAM 9/10, playback, grafika i BLACK w późniejszych blokach |

Czasy w tabeli to przesunięcia względem początku sceny; w projekcie zapisujemy rzeczywiste adresy LTC. Wszystkie ujęcia mają tytuł i notatki, w tym polskie znaki, przecinki, cudzysłowy i kilka wierszy. Na jednej trasie bloki nie nakładają się; na różnych trasach celowo występują równocześnie.

## Przypadki odbioru

| ID | Próba | Oczekiwany wynik |
| --- | --- | --- |
| A01 | Start aplikacji, nowy projekt, otwarcie/zapis kopii. | Domyślny tryb próby; brak poleceń do sprzętu przed świadomym przejściem do trybu live i ARM. Źródła, notatki, adresy i ustawienia przechodzą przez zapis/odczyt. |
| A02 | Połączenie Constellation 4K; odczyt wejść, M/E, AUX i makr. | Zgodność z rzeczywistym modelem. Nazwy/identyfikatory źródeł, liczba wyjść i możliwości przejść odpowiadają ATEM Software Control. |
| A03 | Dziesięć źródeł, następnie projekt do 40 źródeł. | Możliwość wyboru i opisania wszystkich źródeł; przewidywalna obsługa na jednym ekranie. Brak założenia, że każde źródło jest dostępne na każdej trasie. |
| A04 | Ujęcie z nieistniejącym wejściem, niedostępnym AUX/M/E albo nieobsługiwanym przejściem. | Jasny komunikat i wstrzymanie niewykonalnego polecenia. Brak wysłania polecenia do innej trasy lub zastąpienia go nieuzgodnionym przejściem. |
| A05 | LTC przez SSL 2+, prawidłowy i błędny kanał; poziom za mały, prawidłowy i przesterowany. | Stabilne odczyty na właściwym kanale; czytelne brak/utrata synchronizacji przy błędnym sygnale. Karta używana zgodnie z wyborem, bez zmiany domyślnego wejścia Maca. |
| A06 | Kolejno 24, 25, 29,97 NDF, 29,97 DF i 30 fps. | Wybrany projekt i generator zgodne. Brak dryfu numeracji; prawidłowe DF na granicy minut i co dziesiątą minutę. Błędny DF/fps nie uruchamia poprawnej realizacji pozornie. |
| A07 | ARM w połowie aktywnego ujęcia; DISARM, ponowne ARM, RESUME. | Wyjścia otrzymują stan aktualnej pozycji; jedno polecenie na aktywny blok w przebiegu, bez ponawiania w każdej klatce. Rozbrojenie zatrzymuje automatykę. |
| A08 | Równoczesne Program M/E 1, Preview, M/E 2 i AUX. | Każda trasa ustawia własne źródło w zaplanowanej pozycji; sąsiednie trasy nie przejmują ujęć ani przejść. |
| A09 | Każdy dostępny rodzaj przejścia i kilka długości. | CUT bez zbędnego przejścia; MIX/DIP/WIPE/DVE/STINGER zgodne z możliwościami i konfiguracją ATEM-a. Początek i czas trwania mierzone osobno; ustawienia WIPE/STINGER w mikserze odnotowane. |
| A10 | Przerwa 15–20 s, pozycja przed pierwszym blokiem i po ostatnim; obie polityki gap. | Hold utrzymuje aktualne źródło. BLACK wybiera czarne źródło jeden raz przy wejściu w przerwę, bez seryjnego powtarzania polecenia. Wynik niezależny dla tras. |
| A11 | Ręczny CUT na panelu ATEM podczas automatyki; polityka Pause. | Komunikat o przejęciu i brak kolejnych automatycznych cięć do decyzji operatora. RESUME ustawia ujęcie aktualnej pozycji. |
| A12 | Ta sama próba z Resume at next cue oraz ręcznym przejęciem na innym M/E. | Ręczne źródło pozostaje do następnego bloku objętej przejęciem trasy. Niezależne M/E/AUX kontynuują pracę. Brak powrotu do wcześniejszego ujęcia. |
| A13 | Ręczny wybór z KosaEdit, tabletu, OSC i MIDI; polityka Follow timeline. | Poprawny fizyczny wybór źródła i przewidywalny powrót do kolejnego zaplanowanego bloku; brak przypadkowego uzbrojenia przez sam sygnał LTC. |
| A14 | Odłączyć LTC na 0,1 s, 1 s, 10 s i 60 s przy unlimited holdover. | Zgodnie z timeoutem przejście na zegar wewnętrzny, bez podwójnych lub utraconych zdarzeń z powodu samej zmiany źródła zegara. Odnotowany dryf po dłuższej przerwie. |
| A15 | LTC powraca zgodnie z pozycją holdover; kolejno wszystkie polityki relock. | Return to LTC wraca bez zbędnej decyzji, jeśli nie wystąpił rzeczywisty skok. Require operator pokazuje wybór; Keep internal utrzymuje zegar wewnętrzny. Stan automatyki odpowiada świadomej decyzji. |
| A16 | LTC wraca z różnicą kilku sekund; seek Require operator i Chase timeline. | Jawny komunikat. Dla decyzji operatora brak nieoczekiwanego cięcia; przy chase pojedynczy stan docelowy, bez odtwarzania wszystkich miniętych ujęć. |
| A17 | Limit holdover, np. 5 s; powrót LTC przed i po limicie; druga utrata po wznowieniu. | Limit zatrzymuje zgodnie z ustawieniem; po przekroczeniu brak samoczynnego wznawiania bez wymaganej decyzji. Komunikat nie zapętla się w każdym ticku. Ponowne wznowienie ma świeży timeout/limit. |
| A18 | Skok do przodu, cofnięcie, powtarzanie fragmentu i restart LTC. | Polityka ask/chase działa w obie strony. Każda pętla jest nowym przebiegiem; brak serii spóźnionych poleceń. Program wybiera właściwe źródło po świadomym wznowieniu. |
| A19 | Zatrzymanie generatora, także taki generator, który powtarza nieruchomy adres. | Komunikat i zachowanie odnotowane osobno dla ciszy oraz powtarzanego LTC. Brak przypadkowej emisji kolejnych ujęć przy nieruchomej pozycji; zasady tej odmiany trzeba potwierdzić przed użyciem. |
| A20 | Zegar i LTC od `23:59:59:20` przez północ w 25 fps; powtórzyć DF. | Prawidłowy rollover do 00 bez traktowania go jako dużego skoku. Przygotowane osobne sceny po obu stronach północy; każdy blok wykonywany we właściwej dobie. |
| A21 | Odłączyć Ethernet ATEM-a; powrót przy ręcznym i automatycznym reconnect. | Po utracie brak wysyłania nowych poleceń. Powrót spełnia wybraną politykę; aktualna pozycja jest chased zamiast wykonywania kolejki zaległych cięć. Sprawdzić również utratę w połowie MIX. |
| A22 | Wybrać sceny ręcznie i przez LTC, następnie powtarzające się zakresy dwóch utworów. | Ręczny wybór przy powtórzonym LTC prowadzi właściwy utwór. Automatyczny wybór działa przy jednoznacznych zakresach; konflikt tej samej trasy jest wykryty przed ARM. |
| A23 | Edytować nadchodzący blok podczas uzbrojenia; wyłączyć live edit, sprawdzić undo/redo. | Blokada działa. Przy dozwolonej edycji zmiana przyszłego ujęcia ma przewidywalny rezultat. Powstanie konfliktu/unmapped źródła wstrzymuje automatykę i RESUME nie omija walidacji. |
| A24 | Nagrać ręczne cięcia podczas próby na M/E 1; zakończyć nagranie; nagrać jeszcze raz fragment. | Początki i długości odpowiadają ręcznym zmianom. Powtórzony fragment zastępuje tę samą trasę i przycina/dzieli stare bloki; nie uszkadza opisów, innych M/E ani sąsiednich bloków. |
| A25 | Timeline kamer, sekwencja, lista; przeciąganie, resize, wpisanie LTC, BPM i markery. | Te same dane we wszystkich widokach, edycja w całych klatkach, poprawne snap do uderzeń, brak niezamierzonego overlapu. Notatki są czytelne na jednym monitorze. |
| A26 | Audio referencyjne, fala, odtwarzanie, seek, referencyjne wideo; brak pliku po przeniesieniu projektu. | Poprawne media i fala, czytelny stan brakującego pliku. Odtwarzanie zewnętrznie synchronizowane do LTC zapisuje się jako osobny wynik; pełnej synchronizacji nie zakładamy w obecnej wersji. |
| A27 | Capture przez UltraStudio Recorder 3G: SDI/HDMI, poprawny i błędny format, start/stop, odłączenie, ponowne podłączenie. | Poprawny obraz Program/multiview przy obsługiwanym sygnale; czytelny błąd przy niewłaściwym formacie/sterowniku. Capture nie blokuje zegara ani poleceń. Sprawdzić przełączenie formatu i stabilność po ponownym wykryciu. |
| A28 | Okno operatora na drugim ekranie i tablet z filtrem CAM 2. | Aktualne notatki/odliczanie i jawny stan automatyki; faktyczny Program oddzielony od aktywnego bloku. Tablet pokazuje utratę połączenia, zamiast zostawiać stary stan wyglądający na aktualny. |
| A29 | HTTP, OSC, Companion/Stream Deck i MIDI; prawidłowy i błędny token; DISARM. | Prawidłowe akcje, brak sterowania przy błędnym tokenie, DISARM działa konsekwentnie. HTTP 202 oznacza przyjęcie żądania, a sukces sprzętowy potwierdza Program/log. MIDI velocity 0 nie wywołuje akcji. |
| A30 | Makra ręczne, po sieci i na początku bloku; prawidłowe, nieistniejące i nieobsługiwane makro. ARM/seek także w środku bloku. | Uruchomienie zgodne z listą SDK i indeksem API od 0. Timeline wykonuje makro raz tylko przy dokładnej klatce początku; wejście w środek nie powtarza efektu ubocznego. Błąd jawny. To nie zalicza jeszcze bezpośrednich akcji keyerów/SuperSource/audio/nagrywania z timeline’u. |
| A31 | CSV z wielowierszowymi notatkami, różnymi trasami i wyłączonymi ujęciami; błędny fps/mapowanie. | Zgodne źródła, czas, trasy i opisy po ponownym imporcie; jawne odrzucenie niezgodności. Import zastępuje wybraną scenę i nie zmienia innych scen. |
| A32 | EDL CUT/MIX; próba WIPE, AUX, obcego reel i pliku z Premiere/Resolve. | Obsługiwany podzbiór przechodzi przez eksport/import. Nieobsługiwany zakres jest jawnie odrzucony. Obcy reel wymaga mapowania; zgodność z konkretnym programem potwierdza test pliku, nie sama nazwa CMX3600. |
| A33 | Wersja schematu projektu spoza obsługiwanej, uszkodzony JSON i niepoprawne liczby klatek. | Czytelny błąd bez awarii procesu i bez nadpisania otwartego projektu. Niepoprawny projekt nie zostaje uzbrojony przez przycisk, RESUME ani zdalną akcję. |
| A34 | Tryb EN/PL na jednym monitorze, logi, ustawienia, formularze i strona operatora. | Zapisana lista pozostałych tekstów do lokalizacji; główne funkcje dostępne bez drugiego monitora. Pełne tłumaczenie oznaczamy jako niezakończone do usunięcia wszystkich braków. |
| A35 | Pełny koncert próbny 60–120 min z referencyjnymi mediami, capture i kilkoma tabletami. | Brak brakujących/podwójnych cięć, zawieszania zegara, narastającego dryfu lub pamięci. Zapisać CPU/pamięć/temperaturę, wszystkie utraty połączenia i odstępstwa. |

## Pomiar dokładności jednej klatki

Wymaganie dotyczy chwili zmiany obrazu na wyjściu miksera, nie momentu odświeżenia etykiety w aplikacji. Kalibrację wykonujemy oddzielnie dla danego Maca, sieci, miksera, jego trybu obrazu i formatu LTC.

1. Przygotować serię naprzemiennych CUT między dwoma łatwo rozpoznawalnymi obrazami; co najmniej 100 przełączeń do kalibracji, następnie co najmniej 1000 do odbioru przy normalnym obciążeniu.
2. Nagrać Program i LTC na wspólnej osi czasu. Zdekodować LTC w nagraniu i wskazać pierwszą klatkę nowego źródła. Dla MIX mierzyć początek przejścia osobno od końca.
3. Dla każdego przełączenia policzyć `błąd = rzeczywista klatka przełączenia − zaplanowana klatka`. Zapis ma uwzględniać wybrany fps, DF/NDF oraz przejście doby.
4. Zmierzyć średnie opóźnienie i rozrzut, ustawić offset, ponowić serię bez zmiany toru. Dodatni offset programu wysyła polecenia wcześniej.
5. Celem odbioru jest każde przełączenie w zakresie ±1 klatki, bez braków i duplikatów, także przy działającym capture i sieci operatorów. Zapisać minimum, maksimum, percentyle i liczbę przekroczeń. Jeśli cel nie jest osiągnięty, wynik pozostaje niezaliczony i analizujemy zegar/LTC, obciążenie, sieć oraz zachowanie konkretnego ATEM-a.

Nie przenosimy zmierzonego offsetu bez sprawdzenia na inny tryb obrazu, mikser lub komputer. Podgląd UltraStudio może mieć własne opóźnienie; sam zrzut okna podglądu nie wystarcza do pomiaru klatki na Programie.

## Kryteria zakończenia pierwszego odbioru

- Wszystkie przypadki aktualnie wdrożonych funkcji mają zapisany wynik, a krytyczne przypadki synchronizacji, ręcznego przejęcia, rozłączenia i DISARM są zaliczone na fizycznym zestawie.
- Znane ograniczenia i niezaliczone przypadki są opisane; użytkownik zna ich wpływ na konkretną realizację.
- Projekt odbiorczy, logi, nagranie pomiarowe i ustawienia są zachowane, aby ponowić odbiór po zmianie firmware/SDK/build.
- Próba pełnej setlisty została przeprowadzona przed pierwszym użyciem w emisji.

Funkcje oznaczone „Plan” w REQUIREMENTS.md mają osobny odbiór po implementacji: PTZ, adaptery innych marek, pełne akcje timeline’u, tekst/metrum/zmiany tempa, pełne interchange, pakiety mediów oraz współpraca online. Ich brak nie jest ukrywany pod wynikiem obecnych testów.

## Odbiór zmian 0.4

- Ustaw Control tylko dla potrzebnych M/E/Preview/AUX; zapisz projekt i wczytaj go ponownie. Porównaj routing i ustawienia pozostałych wyjść przed połączeniem i po nim.
- Sprawdź ręczny CUT, timeline, HTTP, OSC i MIDI do udostępnionego oraz zablokowanego wyjścia. Zablokowane polecenie nie może zmienić stanu miksera. Cofnięcie zgody musi rozbroić automatykę.
- CUT Program powinien zachować Preview i wybór kluczy następnego przejścia. AUTO wymaga zgody na Program i Preview. Zweryfikuj docelową trasę, długość i zmianę tła na realnym modelu.
- Obserwuj kafelki wszystkich wyjść, także AUX pozostawionych w stałym routingu. Sprawdź stan po odłączeniu i odświeżeniu połączenia.
- W REC wybierz Program, Preview i AUX, również bez zgody na sterowanie. Wykonaj niezależne zmiany z panelu ATEM. Sprawdź bloki, punch-in, Undo i końcówki przy Stop REC. Wszystkie używane wejścia muszą być mapowane w projekcie.
- Zmierz różnicę między fizycznym cięciem a zapisaną klatką. Sprawdź szybkie sekwencje: odczyt stanu odbywa się co około 40 ms i może pominąć zmiany szybsze od odczytu.
- Nagraj co najmniej 60 minut SDI/HDMI z embedded audio. Odtwórz MOV, porównaj synchronizację na początku i końcu, czas, liczbę klatek i kanały audio. Powtórz dla USB/kamery Maca i wybranego oddzielnego wejścia audio.
- Sprawdź Stop recording, Stop capture i wyjście z aplikacji podczas nagrania. Plik musi być domknięty. Błąd domykania powinien pozostawić aplikację otwartą z komunikatem.
- Na kopii testowej sprawdź brak audio/wideo, zmianę formatu, wyjęcie kabla, przeciążenie i pełny dysk. Błąd musi być jawny, a istniejący plik nie może zostać nadpisany.

## Odbiór zmian 0.7

Ta lista jest planem do wykonania. Wyniki programowe zapisujemy oddzielnie w raporcie wersji, a stan sprzętowego odbioru nadal wymaga wpisów operatora.

| ID | Próba | Oczekiwany wynik |
| --- | --- | --- |
| A36 | Save projektu, zmiana utworu i playhead, quit/relaunch; osobno wyłączenie obu opcji startu. | Ostatni zapisany plik wczytuje się bez Play, ARM, Follow LTC i przy 1x. Przywracanie pozycji działa zgodnie z opcją; wyłączenie go wybiera pierwszy utwór. Brak pliku daje komunikat/log i możliwość Open. Unsaved edits pozostają w recovery. |
| A37 | Przenieść plik projektu w Finderze, Open recent, wyczyścić listę. | Bookmark odnajduje plik, jeśli macOS potrafi go rozwiązać; w przeciwnym razie operator otwiera go jawnie. Czyszczenie listy nie usuwa plików ani recovery. |
| A38 | Utwór z Program/Preview/AUX, markerami i wideo; zmienić start o +60 s, potem -60 s. | Domyślny tryb przesuwa całą zawartość dokładnie o tę samą liczbę klatek. Source In/Out nie zmienia się. Undo/Redo obejmuje całą operację; zmiana nie wykonuje samodzielnego seek lub CUT. |
| A39 | Zmienić tylko granice, skrócić utwór, zmienić BPM, wpisać końcową granicę doby i błędny zakres. | Adresy zawartości pozostają stałe w trybie granic. Ostrzeżenia pokazują dane poza utworem; walidacja blokuje niewłaściwy zapis/ARM. BPM nie rozciąga ujęć. Zakresy poza dobą i NaN i nieskończone liczby są odrzucane. |
| A40 | Add/Duplicate/Delete, przeciągnąć kolejność w obu listach, Arrange z przerwą; Undo/Redo. | Nowe kopie mają odrębne ID. DnD zmienia kolejność bez zmiany TC. Arrange przesuwa zawartość atomowo; nie usuwa mediów źródłowych. Delete wymaga potwierdzenia. |
| A41 | Cue list z równoczesnymi wyjściami, ręcznym zaznaczeniem, filtrami, wyszukiwaniem i alternatywną kamerą. | Aktywne wiersze i etykiety ACTIVE są czytelne; zaznaczenie do edycji jest odrębne. Zmiana wyboru kamery nie zmienia zapisanej timeline. Follow przewija aktywny widoczny wiersz; filtry nie przywracają ukrytych danych. |
| A42 | Przeciągnąć i skalować kolumny, zmienić font/wiersz, wyłączyć Follow, ponownie uruchomić aplikację. | Konfiguracja wraca po starcie; Status i Timecode pozostają. Kontrolki i długie opisy są osiągalne przy małym oknie. |
| A43 | Wszystkie szybkości 0,25-2x, zmiana podczas odtwarzania, hold +/- i utrata focus/dialog, Stop/seek. | Pozycja i ułamek klatki pozostają ciągłe. Nudge wraca do wybranego tempa i nie zostaje aktywny po dialogu. Native playhead i TC poruszają się zgodnie. Fizyczne przejście zachowuje ustawioną długość klatek. |
| A44 | Speed przy monitor-only LTC, Follow LTC, holdover i REC; wideo referencyjne razem z live capture A/V. | Sam monitor pozwala zmieniać szybkość. Follow/holdover i REC przełączeń działają przy 1x. Referencja śledzi ręczne tempo; live capture/nagranie zachowuje rzeczywisty czas próbek i synchronizację audio. |
| A45 | Float/Dock wszystkich paneli, drag za uchwyt i pasek tytułu, resize/collapse/close, Focus/minimalizacja oraz odłączenie monitora. | Panele zmieniają miejsce, nie klonują treści; położenie i rozmiary wracają. Ukryte okna nie pozostawiają dodatkowej animacji. Po odłączeniu monitora panele są w dostępnym obszarze. Zegar działa podczas zmiany układu. |
| A46 | Export/import user preferences i Workspace na osobnym profilu; uszkodzony JSON i obca wersja. | Konfiguracja jest przenośna; projekty, recent paths, tokeny i zgody miksera nie przechodzą przez eksport. Okna importu mają poprawne pozycje ekranu; błąd jest widoczny i nie uszkadza bieżących danych. |
| A47 | Duży podgląd wideo, Fit/Fill, full screen, TC/Program/NEXT overlays, brak lub poza zakresem pliku. | Czytelny duży obraz, proporcje/crop zgodne z opcją, wspólny odtwarzacz bez drugiego dekodera. Brak pliku i Outside video segment są jawne; zamknięcie okna nie kończy realizacji. |
| A48 | Na kopii wpisać bardzo wysoki dodatni BPM, np. 1e300; włączyć Beat grid/Snap i przeciągać ujęcia przy różnych zoomach. | Siatka ma liczbę linii ograniczoną do widocznych pikseli, interfejs nie zawiesza się. Beat mniejszy od klatki korzysta z siatki klatek; zwykły BPM i magnes zachowują poprawne granice. |

Po zmianie kolejności utworów sprawdź przyciski Companion wybierające utwór po numerze. Wersja 0.7 nie rozszerza API 0.4 ani modułu 0.1.0 o edycję setlisty, prędkość lub konfigurację okien.

## Odbiór zmian 0.9.5

To plan prób na docelowym stanowisku, bez deklarowania ich zaliczenia przez testy programowe. Zachowaj WAV, sidecar, projekt i zewnętrzny zapis Program/LTC z tej samej sesji. Dla Scarlett wpisz dokładnie Solo/2i2, generację 4, wersję firmware, kanał oraz częstotliwość wejścia.

| ID | Próba | Oczekiwany wynik |
| --- | --- | --- |
| A49 | Start monitorowania LTC, Record received LTC w nowej lokalizacji, 60 s sygnału, Stop LTC recording. Powtórzyć bez Follow i bez ARM. | Surowy WAV zawiera rzeczywisty odebrany kanał, PCM 24-bit w częstotliwości wejścia. Odczyt TC z pliku odpowiada generatorowi. Nagranie nie jest odtwarzane i nie uzbraja realizacji; istniejący WAV nie jest nadpisywany. |
| A50 | Wybrać osobne wejście muzyki; Mono i Stereo, dwa różne kanały. Start/Stop audio przed, podczas i po REC przełączeń. | WAV/BWF ma właściwe kanały i własny zakres czasu. REC miksera zapisuje bloki niezależnie od pliku. TimeReference pierwszej próbki, fps/DF, opis i wyświetlany First sample TC zgadzają się z zegarem realizacji. |
| A51 | Nagranie audio 1x ze stabilnym LTC, następnie osobne próby z seek, pauzą i zmianą szybkości. | Pierwszy BWF TC pozostaje stały; JSON clock-events opisuje późniejsze zmiany. Zmiana zegara nie wstawia niejawnej ciszy ani nie zmienia liczby zapisanych próbek. Zachowanie dopasowania do timeline należy zweryfikować według bieżącego manualu. |
| A52 | Stop, próba New/Open podczas zapisu i zwykłe Quit po zakończeniu REC przełączeń. Na kopii sprawdzić odłączenie wejścia, zmianę częstotliwości, brak próbek i błąd zapisu. | New/Open wymaga ukończenia WAV i przypisania. Writer kończy przyjęte próbki i nagłówki przed zwykłym Quit; przy błędzie pozostaje jasna przyczyna i przyjęty fragment. Brak początkowych próbek nie jest udanym take. WAV i sidecar nie są nadpisywane. Długi take zachowuje poprawny RIFF/RF64. |
| A53 | Kilka utworów z różnymi nagraniami i jeden wspólny plik, Selected song/Whole setlist i zmiana projektu. | Waveform każdego przypisanego utworu jest widoczny, także niezaznaczonego. Czas i wyświetlany fragment odpowiadają przypisaniu. WAV LTC użyty do importu nie staje się waveformem muzyki; nieaktualne odczyty poprzedniego projektu nie wracają. |
| A54 | Wielowierszowy opis i osiem kolorów utworów; Save/Open, Undo/Duplicate, Operator/Director/tablet. | Opis i kolor pozostają z utworem. Whole setlist pokazuje nagłówki segmentów; Show song descriptions i kolejność/ukrycie sekcji są respektowane. All upcoming cameras nadal pokazuje kompletną kolejkę. |
| A55 | Drag za uchwyt i tytuł między czterema dokami oraz grupami Tabs/Horizontal/Vertical. Puszczenie poza celem, następnie zmiana projektu w trakcie ruchu. | Wstawienie przed/za odpowiada wskazanej stronie. Przyciski nie uruchamiają drag. Puste doki przyjmują panel, a anulowany lub stary ruch nie przestawia nowego projektu. Zwijanie i rozwijanie działa w całym obszarze przycisku 30×28 pkt. |
| A56 | Nowy projekt, Save, Open i ponowny start z wyłączonym/włączonym Reopen last project. | Nowy projekt ma 10 kamer, zero utworów i wirtualny mikser. Zapisany projekt otwiera swoją zawartość; clock/ARM/Follow nie startują samodzielnie. |
| A57 | Dwa zapisane projekty z takim samym ID/range utworów, ale charakterystycznymi różnymi ujęciami i nazwami kamer. Wczytywać je naprzemiennie, także po REC. | Banner i timeline odpowiadają nowemu plikowi. Stare bloki/etykiety, opóźnione zdarzenie clock i końcówka poprzedniego REC nie zmieniają nowego dokumentu. |
| A58 | Scarlett Solo i 2i2 4th generation: monitor, jeden start Follow, stop, ponowne podłączenie; powtórzyć 20 razy dla dostępnych kanałów. | Jeden start włącza Follow; zdrowy monitor jest ponownie używany. Benign startup nie wyłącza zdrowego wejścia. Rzeczywista utrata/zmiana formatu jest zgłoszona. Received LTC, LTC LOCK i show clock mają odrębne, poprawne stany. |
| A59 | Dwuklik w kompaktowej setliście i Setlist manager podczas odtwarzania 1x, 2x i 8x; Go to song; osobno Follow LTC i REC. | Ręczny clock przechodzi do początku utworu bez utraty szybkości/kierunku. Follow/holdover i REC przełączeń zachowują blokady ręcznej nawigacji. Zwykłe zaznaczenie do edycji nie wywołuje przypadkowego seek. |
| A60 | Save/Open ustawień wejścia osobnego WAV, Mono/Stereo, kanału i folderu; odłączyć zapisaną kartę. | Ustawienia wracają przy zatrzymanym nagrywaniu. Brak zapisanej tożsamości urządzenia wymaga świadomego wyboru dostępnego wejścia. Wyjście odsłuchu i domyślne urządzenie systemu pozostają niezależne. |
| A61 | Stabilne nagranie 1x rozpoczynające się przed pierwszą piosenką i kończące po drugiej, z przerwą między nimi. | Dopasowanie zapisuje Source In/Out każdego przecięcia, waveform i odsłuch używają właściwych sekund. Przerwy pozostają w oryginalnym WAV, bez nowych utworów w istniejącej setliście. Własne wcześniej dodane audio jest zachowane; Replace dotyczy wybranej piosenki. |
| A62 | Nagranie przy pustej setliście, następnie nagranie przechodzące przez północ TC. | Powstają utwory z nazwy pliku dla użytecznych zakresów; można je nazwać ręcznie. Przejście doby jest podzielone z właściwymi źródłowymi sekundami. Oryginał nadal jest jednym WAV. |
| A63 | Pauza, wstecz, 2x i dwie próby tego samego utworu w jednym pliku. Wyłączyć automatic, potem Place recorded audio. | Fragmenty nie-1x nie są przypisywane jako zwykłe klipy. Pierwszy użyteczny fragment danego utworu jest przypisany, kolejne jawnie opisane do ręcznego In/Out. Plik zachowuje całość. Wyłączenie automatic zachowuje metadane; Place jest jawne i ma Undo. |
| A64 | Zakończyć audio podczas REC lub blokady edycji; kilka plików w kolejce. Save/Quit/Open chronionego projektu, potem unlock/disarm/Stop REC. | Kolejka FIFO i ostatnie źródło wracają z TC/próbkami, bez edycji chronionej timeline. Po umożliwieniu edycji następuje dopasowanie. Quit czeka na finalizację i dozwolone dopasowanie przed Save; New/Open nie porzuca aktywnego pliku/kolejki. Replace ostatniego źródła pozostaje po ponownym otwarciu. |

## Odbiór zmian 0.9.6

To plan prób na kopii projektu i docelowym stanowisku. Testy programowe nie potwierdzają pracy fizycznej karty capture ani odsłuchu.

| ID | Próba | Oczekiwany wynik |
| --- | --- | --- |
| A65 | LTC input w Bottom i na boku, różne szerokości; aktywny monitor/Follow i długi status. | W szerokim panelu przyciski są obok timecodu/statusu, panel nie marnuje wysokości. Wąski układ zawija się czytelnie, bez zgubionych kontrolek. Monitor/Follow nie zmieniają działania przy zmianie rozmiaru. |
| A66 | Network server w Bottom i na boku, zatrzymany/startujący/działający/błąd; długi adres i osobne HTTP/OSC. | Szeroki poziomy i wąski pionowy układ mają czytelne przyciski oraz rzeczywiste statusy. Rozmiar/położenie pozostają po Save/Open; nie uruchamiają same serwera. |
| A67 | Switcher status z Program/Preview/AUX, krótkie i wielowierszowe nazwy, REC i przejście. | Wszystkie kafelki mają 84 pkt wysokości, nazwa do dwóch wierszy i pełny tooltip. Ikony nie zmieniają wysokości ani odstępów. Widoczność kafelków nie zmienia uprawnień miksera. |
| A68 | Kamera Maca/USB bez wybranego audio: start capture, nagraj MOV i zatrzymaj; odtwórz zapis. | Przycisk zapisu obrazu jest dostępny przy działającym wejściu wideo. MOV ma ścieżkę wideo i brak ścieżki audio; plik ma poprawną długość/obraz oraz finalizację. |
| A69 | Wybrane audio dla capture: nagraj A/V, potem osobno próbę z niewysyłającym/odłączonym wejściem. | Przy prawidłowych próbkach MOV ma zsynchronizowany obraz/dźwięk. Brak wybranego audio jest jawnie zgłoszony, nie prowadzi do niejawnego zapisu video-only. |
| A70 | Na DeckLink/UltraStudio sprawdź osadzone audio oraz świadome wyłączenie zapisu audio. | Włączone osadzone audio pozostaje wymagane w A/V. Video-only pomija ścieżkę audio świadomie, zachowując obraz i wybrany kodek. Ustawienie wraca z projektu. |
| A71 | Podczas przygotowania/zapisu/finalizacji próba zmiany opcji, źródła, projektu i stop capture. | Niedozwolona zmiana ma jasny status. Stop działa, writer kończy przyjęte próbki, a opóźnione callbacki starego dokumentu nie uruchamiają zapisu w nowym projekcie. |

## Odbiór zmian 0.9.7

Poniższe scenariusze wymagają kopii projektu i przygotowanego stanowiska. Wynik protokołu testowego lub propozycja audio nie potwierdzają fizycznej synchronizacji. Zapisz dokładny model/firmware HyperDeck, fps projektu i urządzenia, nośnik, format wejścia oraz materiał referencyjny.

| ID | Próba | Oczekiwany wynik |
| --- | --- | --- |
| A72 | Cmd+, i Workspace > Preferences; wyszukiwanie EN/PL: LTC, director zoom, drift, audio, panele. | Jedno okno, 18 sekcji w 4 grupach. Szukanie i wyczyszczenie pola nie uruchamiają usług ani nie zmieniają projektu; panelowe koło zębate otwiera właściwą sekcję. |
| A73 | Preferences > Timeline and playback: wysokość 36 i 120, zoom, Follow, scope, snapping i szybkość; porównać pasek timeline. Save/Open. | Te same wartości i ograniczenia, przywrócenie projektu bez podwójnych ustawień. Keyboard shortcuts opisuje rzeczywiste klawisze. Workspace udostępnia całe dokowanie/grupy/presety. |
| A74 | Follow przy szerokościach 220, 300, 600 i 1100; 1x/8x, Selected song/Whole setlist, wideo i waveformy. | Follow pozostaje dostępny i wyróżniony po włączeniu. Wskaźnik jest płynny; przełączanie aktywnego shota i resizing nie gubią zaznaczenia/uchwytów ani starych etykiet po zmianie języka. |
| A75 | Operator i tablet: zakres 15 s, 30 s, granice 1/120, pauza, reverse, ukrycie paska i sieć offline. | Zielony pasek wypełnia się do początku; aktywny pełny czerwony NOW. Countdown osobno. Parametry wracają po Save/Open i respektują Selected camera/All upcoming cameras. Offline nie animuje starego stanu. |
| A76 | Dwuklik Program: alternatywa i lead 5 s, Enter/Escape, Full editor; Preview/AUX i blokada projektu. | Alternatywa zapisuje się razem ze szkicem, anulowanie nic nie zmienia. Bez odpowiedzi jest zaplanowana kamera. Pola nie są pokazane na Preview/AUX. Stary szkic nie zmienia nowego dokumentu. |
| A77 | HyperDeck Extreme: jawne Connect do hosta, odczyt modelu/TC/nośnika/listy funkcji, Refresh po zmianie nośnika. | Stan odpowiada urządzeniu; nieobsługiwane polecenia są niedostępne. Otwarty projekt nie łączy ani nie uruchamia playback/REC/follow. Remote override dotyczy sesji, nie trwałej konfiguracji. |
| A78 | HyperDeck Play/Pause/Stop, szybkości, loop/single, klatka/jog/shuttle, Go to TC i cue klipu. | Właściwy klip/pozycja/kierunek według zgłoszonej obsługi. Ręczny transport wyłącza follow. Brak automatycznego powtórzenia komendy po timeout/reconnect. |
| A79 | HyperDeck Record z poprawnym dyskiem, błędem wejścia/dysku, Stop oraz Disconnect w nagraniu. | REC zapala się tylko po potwierdzonym record. Żądanie i błąd są widoczne. Stop kończy nagranie, Disconnect go nie zatrzymuje; operator potwierdza stan urządzenia. |
| A80 | HyperDeck anchor 90000→0 przy 25 fps, deck timeline i Clip ID, offset ze znakiem, Play/Stop/seek/LTC. | Mapowanie daje właściwą klatkę. Follow jest jawne, nie wysyła Record; tolerancja 8f i odstęp 2 s ograniczają korekty przy stabilnym materiale. |
| A81 | HyperDeck przed zakresem, koniec klipu, niezgodne fps, brak compound commands, stary callback po zmianie projektu. | Stop/czekanie przed zakresem, jasny błąd/wyłączenie follow poza możliwościami. Nowy dokument nie przejmuje starych komend. Przy ponownym połączeniu follow trzeba włączyć jawnie. |
| A82 | AudioMatch: wybrany utwór, muzyka i długi film tego samego wykonania; odcinek 4-90 s, nowy fragment po raz drugi, Cancel. | Postęp w tle, anulowanie bez zmian projektu, ponowne użycie niezmienionego źródła. LTC-only, brak audio i zbyt długa/niewyróżniająca referencja mają jasny wynik. |
| A83 | Dopasowanie z refrenami/pogłosem, kilka propozycji i Tentative. Preview każdej, potem jawne Apply. | Similarity nie jest traktowane jako prawdopodobieństwo. Osobny player zaczyna wyciszony i nie przesuwa TC. Apply wymaga podglądu aktualnej propozycji; tylko wideo zmienia przypisanie, z Undo i Save. |
| A84 | Audio In inne niż source In; przykładowo query60 s pasuje do video300 s przy audioIn0. | VideoIn240 s, dotychczasowy audio TC, In/Out i ujęcia pozostają. Koniec ograniczony materiałem. Wynik przed początkiem filmu wymaga ręcznej korekty lub innej referencji. |
| A85 | Po analizie zmienić plik na dysku, utwór, projekt, blokadę albo źródłowy zakres; także ponownie otwarty ten sam UUID. | Nieaktualnego wyniku nie da się zastosować; należy ponowić analizę. Przyjęty klip wraca z projektu, tymczasowy wynik analizy nie zastępuje zapisu. |
| A86 | Preferences > Director: Timeline zoom; porównać okno reżysera i zwykły edytor. Switcher > Output control. | Zoom reżysera współdzielony z jego oknem i niezależny od edytora. Link Output control otwiera rzeczywiste zgody M/E/AUX, REC i makr bez samodzielnego przełączania wyjść. |
| A87 | Pełna próba LTC/ATEM/HyperDeck, audio/video, operator/tablet i Companion; zaznaczenie, resize i zmiana języka przy odtwarzaniu. | Rejestrować czas reakcji, dropy i fizyczny obraz zamiast zakładać stały procent przyspieszenia. Oddzielne REC mają zgodne statusy; brak niezamierzonego transportu po zmianie projektu/okna. |


## Odbiór zmian 0.9.9

Na kopii projektu z co najmniej dwoma utworami i ujęciami Program/Preview/AUX:

1. Kliknij ujęcie prawym przyciskiem, skopiuj samą nazwę i wklej ją na inne ujęcie. Powtórz dla opisu z kilkoma akapitami oraz pary nazwa/opis. Sprawdź identyczny tekst, niezmienione kamery, trasy i czasy oraz jedno Undo dla pary.
2. Skopiuj zwykły tekst z edytora i wklej go jako nazwę lub opis. Para pól wymaga skopiowania przez Copy name and description. Dotychczasowe Cmd+C/Cmd+V nadal kopiuje pełne główne ujęcie.
3. Przeciągnij prostokąt od pustego miejsca toru przez kilka klocków. Shift+klik dodaje i usuwa pojedyncze ujęcie; Shift+przeciągnięcie dodaje do wyboru. Escape anuluje prostokąt. Zaznacz ujęcia z dwóch utworów w Whole setlist i z różnych wyjść.
4. Delete/Backspace przy fokusie timeline usuwa cały wybór. Jedno Undo przywraca komplet ujęć. Podczas pisania opisu Delete usuwa znak tekstu. Sprawdź oba widoki Camera lanes / Edit track i maksymalne oddalenie z wąskimi ujęciami.
5. Przeciągnij zwyczajnie środek i obie krawędzie ujęcia; sprawdź przesuwanie, długość, magnesy i dwuklik otwierający mały edytor. Wybór wielu ujęć nie jest funkcją grupowego przesuwania.
6. Zablokuj projekt i sprawdź, że zaznaczanie działa, a usuwanie i wklejanie nie zmieniają projektu. Powtórz przy ARM z wyłączoną i włączoną edycją. Wklejenie z menu dotyczy tylko klikniętego ujęcia, nawet przy większym zaznaczeniu.
7. Zaimportuj moduł Companion 0.3.0. Sprawdź presety FRAME -1 / +1, PREV / NEXT CUT i opcję przejścia przez całą setlistę. Przy Follow LTC lub zapisie przełączeń nawigacja ma być odrzucana.
8. W Companion ustaw nazwę/opis aktywnego i następnego ujęcia z tekstu oraz ze zmiennej. Sprawdź uprawnienia edycji, komunikat last_command_error przy blokadzie i feedback liczby zaznaczonych ujęć. Zmień domyślną nazwę REC kamery i sprawdź nowe nagranie przełączeń.
9. Otwórz ponownie projekt i sprawdź odrzucenie starego polecenia edycji (inny documentSessionID), a po odświeżeniu feedbacku wykonaj nową edycję. Po odłączeniu sieci feedback znika; polecenia nie są automatycznie ponawiane.
10. Zapisz projekt, otwórz inny, wróć i porównaj nazwy oraz opisy. Zaznaczenie jest bieżącym stanem edycji, a nie zawartością projektu. Sprawdź odtwarzanie oraz przełączanie wyjść na własnym zestawie realizacyjnym.


## Odbiór zmian 0.9.10 - automatyczne źródła REC

1. Na kopii projektu połącz ATEM i włącz nagrywanie wybranych Program/Preview/AUX. Użyj nieprzypisanego wcześniej SuperSource 1, potem przełącz na inną kamerę albo naciśnij STOP REC.
2. Sprawdź nową kamerę z nazwą SDK miksera i właściwym fizycznym input ID oraz nagrany blok w czasie tego użycia. Ten zapis dotyczy wyboru wyjścia SuperSource, nie animacji poszczególnych pól kompozycji.
3. Ponownie użyj tego źródła na innej nagrywanej trasie: kamera ma być jedna, a bloki mają zachować osobne trasy i czasy. Powtórz dla drugiego SuperSource, Media Player, Color/Black, jeśli model udostępnia te źródła na wybranym wyjściu.
4. Zmień nazwę kamery i jej domyślną nazwę REC, nagraj następne użycie. Zachowaj własne nazwy, wcześniejsze ujęcia i przypisania; nie dodawaj duplikatu. Sprawdź Undo/Redo pierwszego bloku wraz z kamerą.
5. Zapisz, otwórz inny projekt i wróć: przypisanie i ujęcia mają pozostać. W projekcie z 40 kamerami dodatkowe wykryte źródło ma zostać zapisane, z ostrzeżeniem istniejącej walidacji dużego projektu, zamiast utraty ujęcia.
6. Sprawdź końcowe ujęcie przy STOP/rozłączeniu oraz odczyt w operatorze i Companion. Nie wykonuj zmian na aktywnej produkcji bez zapisania własnej pracy.


## Szybkie opisywanie ujęć - 0.10.0

- W kopii projektu zaznacz kilka ujęć Shift+klik/prostokątem; Batch zmienia wybrane pola, pozostawia czasy/trasy i cofa całą grupę jednym Cmd+Z.
- Z fokusem na timeline sprawdź Cmd+Shift+D/E/P oraz Cmd+Control+1-9, zmianę modyfikatorów w Preferences > Keyboard shortcuts i zwykłe pisanie w polu opisu. Paleta filtruje listy/ulubione/ostatnie wybory właściwej kamery; Enter stosuje, Escape zamyka.
- Sequential: Enter zapisuje i przechodzi dalej z fokusem w opisie; Shift+Enter dodaje wiersz. Podczas odtwarzania i LTC obserwuj nieprzerwany zegar, brak seek i brak resetu audio/wideo.
- Composer: zmień banki zwrotów projektu, utwórz tekst, zapisz ulubiony, przypisz kamerę i slot. Zapisz/otwórz kopię, sprawdź ulubione, banki, ostatnie wybory i flagi.
- Queue: brak opisu, robocze nazwy, ręczne flagi, kamera/utwór/cała setlista, liczniki i nawigacja bez seek. Ukończenie opisu aktualizuje kolejkę; puste pole i zdjęcie flagi są świadomymi operacjami.
- W Companion zaimportuj moduł 0.4.0 i sprawdź ulubione dla kamery, poprzedni opis, flagi i Previous/Next kolejki. Obserwuj feedback braku uprawnień/nieaktualnej sesji. Opóźnienia sprzętu i FPS oceniaj osobno na zestawie realizacyjnym.


## Stabilność przewijania timeline - 0.10.1

W kopii projektu, przy różnych powiększeniach i w widoku całej setlisty, przeciągaj znacznik przy lewej i prawej krawędzi. Pozostaw wskaźnik nieruchomo przy krawędzi: viewport powinien nadal przewijać się płynnie, a zwolnienie przycisku ma od razu kończyć przesuwanie. Powtórz podczas odtwarzania zegara wewnętrznego, po zmianie rozmiaru panelu i z powtarzającym się TC różnych utworów. Sprawdź zwykłe przewijanie kółkiem/trackpadem oraz oba paski. Zamknij/ponownie otwórz panel po skończeniu przeciągania. Aktualizacja timecodu sama nie może rozpoczynać nowego seek ani wzmacniać auto-scroll. Regresja programowa odtwarza pętlę publishera, ale odbiór fizycznego stanowiska wykonaj osobno po zapisaniu projektu.

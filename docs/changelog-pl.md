# Dziennik zmian
KosaEdit 0.12.1 (38)
20 października 2026 | W porównaniu z 0.12.0 (37), z historią wcześniejszych wydań | Polski

## 0.12.1 w porównaniu z 0.12.0 (37)

Poprawiono rozjeżdżanie się bloków Program, Preview i AUX podczas zmiany powiększenia timeline. Długie ujęcia są wyrównane do wspólnej poziomej osi czasu, także gdy ich szerokość przekracza przygotowany fragment widoku.

| Obszar | W 0.12.0 (37) | W 0.12.1 (38) |
| --- | --- | --- |
| Geometria Program/Preview | Blok szerszy od przygotowanego fragmentu mógł być domyślnie centrowany, dając różne wizualne przesunięcia wierszy. | Jawne wyrównanie do lewej zachowuje wspólne współrzędne początku i końca bloków podczas zoomu. |
| Czasy i sterowanie | Zapisane TC ujęć i trasy projektu. | Bez retimingu, migracji danych ani zmiany tras, zegara czy poleceń miksera. |

### Zakres poprawki
Wiersz kamery renderuje tylko przygotowany fragment timeline, a długi ShotBlock może być od niego szerszy. Domyślne centrowanie zewnętrznej ramki przesuwało taki blok w zależności od jego długości. Jawne wyrównanie do lewej usuwa to dodatkowe przesunięcie. Korekta dotyczy wyświetlania, więc nie trzeba ręcznie przesuwać ujęć ani przeliczać projektu.

Companion 0.4.1, API 0.7 / Feedback 1 i schemat projektu 1 pozostają bez zmian. Wyniki regresji opisuje osobny raport; wydanie nie deklaruje nowych pomiarów FPS ani fizycznego opóźnienia miksera.

## 0.12.0 w porównaniu z 0.11.1 (36)

Wydanie wdraża pięć wybranych usprawnień: kolejkę Companion, zadania mediów w tle, kontrolę ukrytego zaznaczenia, indywidualną mapę klawiatury oraz zbiorcze dopasowanie wideo. Zachowuje poprawki centrum opisów i płynności timeline.

| Obszar | W 0.11.1 (36) | W 0.12.0 (37) |
| --- | --- | --- |
| Companion | Serializacja zwykłych poleceń. | Moduł 0.4.1: STOP/DISARM przed oczekującą zwykłą pracą, TTL 2 s i odrzucanie zadań po utracie feedbacku. |
| Media i otwieranie | Część odczytów mogła blokować interfejs; zbieranie bez szczegółowego postępu. | Inspekcje z limitami, Cancel i postęp plików/bajtów; Open/Recent/Startup/Recovery dekodują projekt w tle. |
| Ukryte zaznaczenie | Wybrane poza widokiem ujęcia trudniej było rozpoznać. | Licznik zaznaczonych/ukrytych/utworów, Show selected i Remove hidden from selection. |
| Skróty | Stałe klawisze timeline i grupy modyfikatorów opisów. | Custom timeline shortcuts: 36 akcji, konflikt/rezerwacje, Default/Reset i import/eksport preferencji. |
| Dopasowanie audio/wideo | Osobna analiza wybranego utworu. | Jeden odczyt koncertu dla grupy utworów, sprawdzenie każdej propozycji i wspólne Apply z jednym Undo. |

### Companion 0.4.1: priorytet i ważność
STOP / DISARM usuwa wcześniejsze niewysłane zwykłe polecenia i wykonuje się po aktywnym HTTP. Naciśnięcia zrobione później mogą działać normalnie; identyczne oczekujące STOP/DISARM współdzielą wynik bez przedłużania TTL. Limit wynosi 32 polecenia łącznie z aktywnym. TTL 2 s liczy się od naciśnięcia, także podczas rozwijania zmiennych. Brak/nieaktualny feedback i zmiana połączenia odrzucają niewysłane zadania, bez odtwarzania po reconnect. Wysłane żądanie nadal może się zakończyć; TTL i STOP nie cofną jego skutków. Zaimportuj pakiet 0.4.1, aby uzyskać tę kolejkę. API 0.7 / Feedback 1 i ID akcji pozostają zgodne.

### Widoczna praca mediów i dokumentu
Inspekcje mają dwa zadania równoległe, cache 24 źródeł, limit całkowity 20 s i 15 s dla ffprobe inspekcji. Dłuższa konwersja i analiza dźwięku mają własny postęp. Find missing media in folder… i Collect portable project… udostępniają Cancel. Zbieranie raportuje pliki/bajty i bieżącą nazwę, sprawdza dostępne miejsce, kopiuje porcjami i publikuje kompletny nowy folder po sukcesie; anulowanie/błąd usuwa częściowy katalog, bez nadpisania istniejącego celu. Open, Recent, Startup i Recovery korzystają z odczytu w tle z Cancel, stanem Reading recovery… i ochroną przed spóźnioną podmianą dokumentu. Start przywraca zapamiętaną pozycję z zatrzymanym/rozbrojonym transportem.

### Zaznaczenie i własna klawiatura
Selection > Show selected odkrywa tory i przewija do wyboru, a przy ujęciu z innego utworu włącza Whole setlist bez zmiany bieżącego utworu realizacji. Nie przestawia zegara. Remove hidden from selection usuwa tylko członkostwo ukrytych elementów, bez kasowania ujęć. Sprawdź licznik przed grupową edycją.

W Preferences > Keyboard shortcuts > Custom timeline shortcuts wybierz akcję, Key i modyfikatory. Konflikt wskazuje zajętą akcję, a zarezerwowane kombinacje są odrzucane. Default dotyczy jednej akcji, Reset timeline shortcuts całej mapy. Export user preferences… / Import user preferences… i zapis konfiguracji projektu zachowują mapę. Fokus, zwykła edycja tekstu i ograniczenia LTC/REC/ARM pozostają; duży podgląd używa własnych klawiszy wstecz/pauza/w przód.

### Jeden koncert, kilka referencji
Reference media lub Preferences > Match video by audio > Match video to whole setlist… otwiera kolejkę. Wybierz pełny koncert/proxy i utwory z przypisanym audio do odsłuchu, ustaw odcinek 4-90 s względem In każdego klipu i użyj Analyse selected songs. Błąd jednego utworu nie blokuje wyników pozostałych. Preview candidate jest wymagane dla każdej wybranej propozycji; zmiana kandydata zeruje sprawdzenie. Apply reviewed selection zapisuje przyjętą grupę w jednym Undo. Czasy utworów, ujęcia, markery i audio pozostają bez zmian; projekt/sesja/pliki/uprawnienia są ponownie sprawdzane. Wyniki są chwilowe; zaakceptowany projekt zapisz Cmd+S.

Sześć PDF PL/EN opisuje nowe działania i zachowuje wcześniejsze możliwości. Schemat projektu 1 pozostaje zgodny; starsze preferencje otrzymują domyślne klawisze. Wyniki oprogramowania należą do osobnego raportu wydania, a odbiór docelowego sprzętu/sieci pozostaje osobnym testem. Wydanie nie deklaruje nowych pomiarów FPS ani fizycznego opóźnienia miksera.

## 0.11.1 w porównaniu z 0.11.0 (35)

Wydanie poprawia pracę w Shot description workspace: nawigacja śledzi wybrane ujęcie, a widoczne menu udostępniają nazwy i pełne opisy z list projektu. Zachowuje dotychczasowe usprawnienia płynności, historii projektu i montażu.

| Obszar | W 0.11.0 (35) | W 0.11.1 (36) |
| --- | --- | --- |
| Queue / Sequential | Wybór i Previous/Next zmieniały samo zaznaczenie. | Wybór, Previous/Next i przejście po Apply and next ustawiają playhead na początku ujęcia we właściwym utworze. |
| Biblioteki tekstów | Szkic centrum opisów wymagał ręcznego wpisywania lub innych narzędzi. | Choose a shot name i Choose a shot description przy polach szkicu korzystają z przypisań do kamery. |
| Wielowierszowy opis | Wybór z biblioteki nie był bezpośrednio dostępny w tym widoku. | Pełny tekst z akapitami trafia do szkicu; Save / Enter zatwierdza. |
| Batch | Ręczne zastępowanie tekstów grupy. | Menu proponują wyłącznie listy wspólne dla wszystkich zaznaczonych kamer. |
| Ochrona pracy na żywo | Zwykłe zasady seek i uprawnień. | Te same zabezpieczenia chronią nową nawigację; Follow pozostaje w wybranym stanie. |

### Szybki przebieg pracy
Otwórz Timeline > Shot description workspace. W Queue lub Sequential wybierz ujęcie: dozwolona nawigacja ustawi wskaźnik na jego początku, także przy zmianie utworu. Wybierz Choose a shot name i Choose a shot description albo wpisz tekst ręcznie. Sam wybór w menu uzupełnia szkic i nie przewija. Save / Enter zapisuje tekst; Apply and next zapisuje i przechodzi dalej. Previous/Next jest nawigacją, więc niezapisany szkic zapisz wcześniej.

W Batch zaznacz pola do zmiany i wybierz tekst z list dostępnych każdej kamerze grupy. Wpisy są kopiowane jako zwykły tekst: późniejsza zmiana biblioteki nie przepisuje ujęć. Biblioteki otwiera Timeline > Manage shot name lists… lub Manage shot description lists…; Description lists… w centrum opisów otwiera bibliotekę opisów. Brak wspólnej listy nie usuwa projektu ani ręcznej edycji.

### Zabezpieczenia i zgodność
Follow LTC / holdover, zapis przełączeń REC, blokada projektu, blokady torów oraz zasady edycji pod ARM nadal obowiązują. Nawigacja nie zatrzymuje LTC/REC, nie nadaje zgody na edycję ani nie wymusza Follow. Pod ARM działa zwykła polityka seek: dozwolone przestawienie może wpłynąć na sterowane wyjścia. Sam zapis tekstu, Batch, Favorites, Composer i kopiowanie poprzedniego opisu nie żądają seek.

Schemat projektu 1, moduł Companion 0.4.0, API 0.7 i Feedback 1 pozostają bez zmian. Listy nadal zapisują się z projektem. Sześć podręczników/dzienników PDF PL/EN ma oznaczenie 0.11.1 (36); przewodnik Companion zachowuje zgodne funkcje. Wyniki testów oprogramowania opisuje osobny raport wydania, a walidacja sprzętowa wymaga docelowego zestawu. Wydanie nie deklaruje nowych pomiarów FPS ani fizycznego opóźnienia miksera.

## 0.11.0 w porównaniu z 0.10.1 (34)

Wydanie wdraża zaakceptowane usprawnienia płynności, montażu i niezawodności. Zachowuje poprawkę awarii scrub z 0.10.1 oraz centrum opisów ujęć. Diagnostyka oddziela oczekiwanie komend, odczyt miksera i dostępność interfejsu; wydanie nie deklaruje nowych pomiarów FPS ani fizycznego opóźnienia miksera.

| Obszar | W 0.10.1 (34) | W 0.11.0 (35) |
| --- | --- | --- |
| Rewizje timeline | Sama edycja etykiety mogła unieważnić geometrię ujęć. | Oddzielne rewizje geometrii, metadanych i mediów ograniczają przebudowy oraz ponawianie waveformów. |
| Diagnostyka | Krótka lista zdarzeń w pamięci. | Trwały ograniczony dziennik, ślad sterowania i eksport session.json, logów, performance.json oraz interface.json. |
| Komendy ATEM | Sterowanie czekało za oczekującymi odczytami stanu. | Priorytet oczekujących komend; trwające SDK kończy się sekwencyjnie. Bez ponawiania i łączenia makr/AUTO. |
| Odzyskiwanie | Jedna kopia; błąd zapisu mógł nie być widoczny. | Status ostatniego zapisu/błędu, do 30 wersji na projekt, podgląd i przywrócenie jako niezapisana zmiana z Undo. |
| Grupy ujęć | Wielokrotny wybór/usuwanie i teksty grupowe; schowek jednego ujęcia. | Przesuwanie wspólnego czasu i Cmd+C/V całej grupy z kamerami, trasami i odstępami; walidacja atomowa i jeden Undo. |
| Precyzyjny montaż | Niezależny trim oraz Q/W. | Rolling z Option, podział Cmd+B i korekta cięcia Option+strzałki o klatkę, z Shift o pięć. |
| Konfiguracja torów | Globalna zgoda edycji i własność wyjść. | Projektowe ukrywanie/blokowanie torów kamera/wyjście; ukryte tory nadal wykonują automatykę i REC. |
| REC miksera | Próbkowanie stanu podczas zapisu. | Callbacki Program/Preview/AUX z czasem odbioru na Macu, ograniczoną kolejką i historią zegara; odczyt jako zabezpieczenie. |
| Media | Linki plików przy utworze. | Menedżer mediów, zatwierdzane relinkowanie wspólnych źródeł, wyszukiwanie unikalnych nazw i przenośny folder Project.kosaedit + Media. |
| Dostęp sieciowy | Jeden token podglądu/sterowania. | Osobne dostępy operatora jednej kamery, reżysera wszystkich kamer i Companion; uprawnienia na serwerze, unieważnianie linków. |
| HyperDeck | Kolejka FIFO transportu. | Priorytet STOP po bieżącej odpowiedzi, usuwanie niewysłanego transportu/REC, poprawny stan przyjęcia i łączenie nieaktualnych absolutnych seek/speed. |
| Opóźnione operacje | Część dropów sprawdzała tylko UUID realizacji. | Setlista i praca z mediami sprawdzają sesję dokumentu, chroniąc ponownie otwarte kopie. |

### Nowe narzędzia montażowe
Przy fokusie timeline zaznacz ujęcia prostokątem albo Shift+klik. Przeciągnij już zaznaczony blok, aby przesunąć wspólny czas grupy; kamery i wyjścia grupy pozostają stałe. Cmd+C kopiuje całość, Cmd+V ustawia najwcześniejszy początek przy wskaźniku. Tryb ręczny wymaga miejsca w wybranym utworze, a Auto scene jednoznacznego utworu dla każdego ujęcia. Kolizja albo blokada odrzuca całą operację.

Option+przeciągnięcie wspólnej krawędzi stykających się ujęć jednej trasy/utworu wykonuje rolling bez przesuwania dalszych czasów. Zaznacz lewe ujęcie i użyj Option+Left/Right o klatkę, z Shift o pięć. Cmd+B dzieli główne ujęcie przy wskaźniku; prawa część używa CUT i usuwa makro/alternatywę początku. Zwykłe strzałki, J/K/L, Q/W i kopiowanie pól z menu zachowują znaczenie. Widoczność/blokady są w Timeline Options i Preferences > Timeline and playback.

### Odzyskiwanie, media i dostęp operatorów
Preferences > Project pokazuje status autozapisu i podgląd wersji po dacie. Przywrócenie zachowuje bieżący plik/konfigurację połączeń i wymaga zgody na edycję. Historia ma do 30 wersji, zwykle nie częściej niż co 30 sekund edycji, z dodatkowym oczekującym flush.

Preferences > Project media manager pokazuje wspólne ścieżki Video/Audio/Proxy/LTC. Relink wymaga oceny propozycji: unikalna nazwa nie potwierdza zgodności nagrania. Collect portable project tworzy nowy folder, kopiuje wspólne źródła raz i zapisuje względne ścieżki; oryginał pozostaje. Przenoś cały folder i otwieraj jego Project.kosaedit.

W Preferences > Network control utwórz link operatora do kamery lub wszystkich nadchodzących ujęć. Link reżysera jest tylko do podglądu wszystkich kamer. W Companion użyj dedykowanego tokenu sterowania; wcześniejszy działa tylko, gdy zgodność jest włączona. Parametry camera/view/control nie rozszerzają dostępu. Sterowanie/feedback tokenem podglądu zwraca HTTP 403, a GET /api/session raportuje rolę. Unieważnienie dotyczy kolejnych żądań i nie cofa już autoryzowanych/wysłanych operacji. Projekt i historia przechowują tokeny bez szyfrowania.

[page]

### Dowody wydajności i ograniczenia
Ślad zachowuje 8192 zdarzeń; kolejka routingu ATEM do 4096. p95/p99 kolejki i p95 potwierdzenia używają czasu odbioru na Macu, z licznikami przepełnienia/nadpisania. Interfejs próbkuje dostępność pętli co 100 ms, zamiast deklarować FPS. Po 250 ms bez potwierdzenia powstaje wpis opóźnienia, bez automatycznego ponawiania komendy. Eksportuj krótko po problemie: Preferences > Event log > Export diagnostic report.

Przyspieszone odtworzenie dwóch godzin wirtualnej realizacji obejmuje 1 440 000 impulsów i 21 600 odcinków Program/Preview/AUX, z dokładną kontrolą sum na wyjściach. To przyspieszony test logiki, nie dwugodzinny odbiór fizycznego sprzętu. ATEM/LTC/audio/capture sprawdź na docelowym zestawie. Wydanie nie deklaruje nowych pomiarów FPS ani fizycznego opóźnienia.

Schemat projektu 1, moduł Companion 0.4.0, API 0.7 i Feedback 1 pozostają zgodne. Nowe pola mają wartości domyślne dla starszych plików. Wspólna bramka wydania obejmuje nowsze regresje opisów, zaznaczeń, uprawnień sieciowych i timeline; pakiet powstaje w świeżym katalogu z kontrolą wymaganych zasobów. Sześć PDF PL/EN opisuje obsługę i zawiera diagramy rolling oraz ról dostępu. Wyniki oprogramowania i odbiór sprzętu są dokumentowane oddzielnie.

[page]

## 0.10.1 w porównaniu z 0.10.0 (33)

Poprawka zapobiega zamknięciu natywnego timeline podczas przeciągania wskaźnika przy krawędzi widocznego obszaru, także na szerokim lub przybliżonym timeline. Scrub i automatyczne przewijanie przy krawędzi pozostają dostępne; zachowano siedem narzędzi opisów z 0.10.0.

| Obszar | W 0.10.0 (33) i wcześniejszych dotkniętych wersjach | W 0.10.1 (34) |
| --- | --- | --- |
| Przeciąganie wskaźnika | Synchroniczna próbka zegara mogła ponownie wejść w scrub i rekurencyjnie wywoływać seek. | Aktualizacja próbki odświeża obraz bez wysyłania nowego wejścia scrub. |
| Przewijanie przy krawędzi | Impuls przewijania mógł wejść w tę samą aktualizację przed jej zakończeniem. | Impulsy myszy i timera są oddzielone od rysowania; zagnieżdżone tick/seek są blokowane. |
| Dotychczasowa praca | Follow timeline, scrub, J/K/L i narzędzia opisów. | Zachowane sterowanie i wszystkie siedem narzędzi opisów. |
| Zgodność | Schemat projektu 1; moduł 0.4.0 / API 0.7 / Feedback 1. | Ten sam schemat, polecenia sieciowe i paczka Companion. |

### Potwierdzona przyczyna i zakres
Oba dostarczone raporty macOS, dla **0.9.8 (30)** oraz **0.9.10 (32)**, wskazują rekurencję natywnego scrubbingu. W źródle 0.10.0 pozostawała ta sama ścieżka: **onScrub > seek > PlaybackState.sample > setSample > tick > tickScrub > onScrub**. Zagnieżdżona próbka ponawiała wejście aż do przepełnienia stosu. Poprawka oddziela rysowanie próbek od obsługi myszy/timera przy krawędzi i blokuje zagnieżdżone tick oraz wysyłanie seek. Dowody dotyczą przeciągania wskaźnika; osobny błąd samego przewijania kółkiem nie został ustalony.

### Praca z poprawioną wersją
Zainstaluj **0.10.1 (34)**, otwórz ostatnio zapisany projekt lub jego kopię odzyskiwania i sprawdź pozycję pracy. Przeciągnij wskaźnik po linijce i przytrzymaj przy obu krawędziach widoku, aby sprawdzić kontrolowane przewijanie na docelowym projekcie i powiększeniu. Follow, scrub i J/K/L zachowują zwykłe uprawnienia zegara/nagrywania. Poprawka nie zmienia czasów ujęć, formatu projektu, mediów, tokenu ani tras miksera. Zainstalowany **Companion 0.4.0** nie wymaga ponownego importu modułu.

Raport wydania opisuje ukierunkowaną weryfikację programową i jej granice. Nie deklarujemy nowych pomiarów FPS ani opóźnienia fizycznego miksera. Wcześniejszy odbiór sprzętowy nie zastępuje próby ręcznej nawigacji w poprawionej aplikacji.

[page]

## 0.10.0 w porównaniu z 0.9.10 (32)

Nowe centrum opisywania ujęć przyspiesza przygotowanie timeline: łączy wyszukiwanie opisów przy bloku, pracę po kolei, zbiorcze zmiany, kreator instrukcji, ulubione i kolejkę brakujących opisów. Edycja metadanych zachowuje odtwarzanie i sterowanie mikserem.

| Obszar | W 0.9.10 (32) | W 0.10.0 (33) |
| --- | --- | --- |
| Wstawianie opisu | Menu list przypisanych do kamery i ręczny tekst. | Wyszukiwanie list, ulubionych i ostatnich wyborów; paleta przy bloku z klawiaturą. |
| Praca nad utworem | Oddzielne otwieranie kolejnych ujęć. | Tryb Sequential: zapis i następne ujęcie, fokus w opisie, bez seek. |
| Wiele ujęć | Wklejanie opisu dotyczyło jednego bloku. | Batch zmienia nazwę i/lub opis grupy atomowo z jednym Undo. |
| Biblioteka instrukcji | Pełne gotowe opisy na listach. | Kreator Subject, Shot size, Movement, Notes z własnymi bankami projektu. |
| Skróty | Nawigacja i dotychczasowa edycja timeline. | Konfigurowalne modyfikatory D/E/P i slotów ulubionych 1-9. |
| Powtarzalne kadry | Kopiowanie tekstu przez schowek. | Jedno polecenie kopiuje wcześniejszy opis tej kamery w utworze. |
| Kontrola przygotowania | Ręczne wyszukiwanie braków. | Kolejka braku opisu, roboczych nazw i flag kontroli z postępem i filtrami. |
| Companion | Moduł 0.3.0 / API 0.6. | Moduł 0.4.0 / API 0.7: ulubione, wcześniejszy opis, flagi i kolejka z feedbackiem. |

Domyślnie Cmd+Shift+D otwiera paletę, Cmd+Shift+E centrum opisów, Cmd+Shift+P kopiuje wcześniejszy opis, a Cmd+Control+1-9 stosuje slot ulubionego. Skróty działają z fokusem na timeline; pola tekstowe zachowują zwykłe pisanie. Zaznacz wszystkie ujęcia kamery w utworze z menu ujęcia, aby szybko nadać wspólną instrukcję.

Ulubione z przypisaniem do kamer, ostatnie wybory, banki zwrotów i flagi kontroli zapisują się w `.kosaedit`, odzyskiwaniu i historii. Starsze projekty pozostają zgodne. Zmiany list/ulubionych nie zmieniają zapisanych opisów ujęć. Blokada projektu i zasady edycji przy ARM obowiązują także nowe narzędzia i akcje zdalne. Zmienione cele/sesje są odrzucane bez częściowego zapisu.

Nowe widoki przeliczają katalogi/kolejkę przy zmianie danych lub filtrów. Aktualizacje zegara i cięcia miksera nie przebudowują indeksu opisów. Zbiorcze opisy i Undo/Redo nie wysyłają nowego planu do Conductor, nie przewijają ani nie przeładowują mediów. Raport testów rozdziela regresje programowe i odbiór fizyczny; nie deklarujemy nowych pomiarów FPS ani opóźnienia sprzętu.


[page]

## 0.9.10 w porównaniu z 0.9.9 (31)

Zapis przełączeń zachowuje teraz prawidłowe źródła miksera brakujące w projekcie. Domknięty odcinek Program, Preview lub AUX może automatycznie dodać SuperSource albo inne wejście zgłoszone przez SDK jako kamerę i zapisać ujęcie z rzeczywistym mapowaniem. Wcześniejsze kamery i własne tytuły REC pozostają.

| Obszar | W 0.9.9 (31) | W 0.9.10 (32) |
| --- | --- | --- |
| Niezmapowane wejście REC | Odcinek był pomijany z informacją o braku mapowania. | Znane wejście SDK staje się kamerą wraz z poprawnym domkniętym odcinkiem. |
| SuperSource i źródła wewnętrzne | Wymagały wcześniejszego mapowania projektu. | Automatyczne dodanie zgłoszonych SuperSource 1/2, odtwarzaczy, generatorów, BLACK input 0, M/E/wewnętrznych i fizycznych. |
| Tożsamość i powtórzenia | Nagranie korzystało z istniejącego mapowania. | Pierwszy wolny dodatni ID projektu i zachowane input ID; jedno wejście jest współdzielone przez odcinki/wyjścia. |
| Opóźnione/końcowe aktualizacje | Brak mapowania mógł pominąć odcinek. | Odcinek przenosi opis wejścia, także przy końcowym domknięciu i opóźnionym/wyczyszczonym stanie UI. |
| Historia projektu | Ujęcia REC obsługiwały Undo i zapis. | Nowa kamera z ujęciami tworzy jeden krok, zapisywany/odzyskiwany w schema 1. |
| Companion | Moduł 0.3.0 / API 0.6 / Feedback 1. | Ta sama paczka/akcje/schemat; nowe kamery są widoczne przez dotychczasowe sources i feedback wyjść. |

### Nagranie odcinka SuperSource
Przygotuj utwór obejmujący TC, połącz mikser i sprawdź, czy zgłasza wymagane wejście. W Output control > Record changes wybierz Program, Preview i/lub AUX. Uruchom REC, wybierz SuperSource na obserwowanym wyjściu, następnie przełącz na inne źródło lub Stop REC. Dopiero domknięty odcinek przecinający utwór tworzy blok i brakującą kamerę. Sam start REC jej nie dodaje.

Przykład: przy 40 zmapowanych kamerach fizycznych nagranie SuperSource może utworzyć CAM 41 z rzeczywistym input ID. Kolejne odcinki Program/Preview/AUX korzystają z tej kamery. Automat nie ma limitu liczby 40 kamer; ręczne Add camera zachowuje ograniczenie 40. Wcześniejsze mapowanie utrzymuje nazwę i własny tytuł REC. Nowa nazwa pochodzi z prawidłowej długiej nazwy SDK, do 256 znaków / 4096 bajtów UTF-8, dalej z krótkiej albo Input <input ID>. Po dodaniu można normalnie nazwać kamerę i przypisać katalogi nazw/opisów.

### Jedna zmiana i granice nagrania
Kamera powstaje tylko wraz z poprawnym odcinkiem: puste, ujemne/przepełnione, poza utworem, zablokowane lub nieaktualne zdarzenia dokumentu nie pozostawiają pustych wpisów. Nieznane wejście bez zapisanego opisu SDK/aktualnego połączonego stanu pozostaje diagnostyką. Odcinek może być przycięty do właściwych utworów, z jednym mapowaniem i jednym Undo dla przyjętej operacji. Save/odzyskiwanie i ponowne otwarcie zachowują zwykłe CameraSource bez zmiany schematu projektu.

Opis wejścia jest przenoszony razem z nagranym odcinkiem. Końcowe domknięcie zachowuje źródło mimo opóźnionej publikacji UI lub czyszczenia po rozłączeniu. Automat nie tworzy źródeł z nieznanego stanu rozłączenia, nie importuje hurtowo nieużytych wejść SDK i nie wysyła zmian konfiguracji miksera. SuperSource oznacza wybór złożonego wyjścia; osobne pola obrazu, parametry keyera i animacja nie są rejestrowane.

### Zgodność Companion i zakres kontroli
Moduł 0.3.0, API 0.6 i Feedback 1 pozostają. Dotychczasowe record-start/record-stop obsługują poprawiony lokalny zapis. Nowe kamery pojawiają się w sources i feedbacku nazw wyjść. Automatyczne presety Program nadal obejmują pierwszych 40 źródeł projektu; dla wyższego ID, np. 41, ręcznie skonfiguruj Route camera i odpowiadający feedback wyjścia. Synchronizacja nazw nadal przyjmuje do 40 wpisów na żądanie. Argument kamery oznacza ID projektu, nie fizyczne input ID.

Regresje programowe obejmują rozpoznawanie źródeł, domknięte odcinki, zapis/Undo AppStore, stare dokumenty i niezależne Program/Preview/AUX. Dokładne wyniki zawiera raport wydania. Testy nie sterowały fizycznym mikserem; routing modelu, czas i kompozycja SuperSource wymagają próby realizacyjnej. Wydanie nie podaje nowych pomiarów FPS ani opóźnienia sprzętowego. Schowek pól, Shift/prostokąt, usuwanie grupy, J/K/L i edycja Companion z kontrolą treści pozostają opisane i dostępne.

[page]

## 0.9.9 w porównaniu z 0.9.8 (30)

Edycja timeline zyskuje schowek pojedynczych pól oraz zaznaczanie i usuwanie wielu ujęć. Companion 0.3.0/API 0.6 dodaje edycję tekstu z kontrolą poprzedniej treści, domyślne tytuły REC kamer, kroki klatka/cięcie oraz feedback zgody na edycję i zaznaczenia. Nadal obowiązują ustawione czasy, J/K/L i uprawnienia wyjść.

| Obszar | W 0.9.8 (30) | W 0.9.9 (31) |
| --- | --- | --- |
| Schowek tekstu | Kopia całego głównego ujęcia i edytory tekstu. | Menu prawego przycisku: nazwa, opis lub oba pola; tylko ujęcie docelowe i dokładna treść. |
| Zaznaczanie timeline | Jedno główne ujęcie. | Prostokąt od pustego pasa, Shift+przeciągnięcie dodaje, Shift+klik przełącza; obwódki także w gęstym podglądzie/setliście. |
| Usuwanie | Pojedyncze ujęcie. | Delete/Backspace przy fokusie timeline, Cmd+Delete albo menu zaznaczonego bloku; jedno Undo dla grupy. |
| Edycja Companion | Import etykiet kamer i sterowanie realizacją. | Nazwa/opis ujęcia z tekstu lub zmiennej; osobna akcja domyślnego tytułu przyszłych bloków REC. |
| Nawigacja Companion | Zegar, J/K/L, pozycje ujęć/markerów. | Poprzednia/następna klatka i cięcie, opcjonalnie przez całą setlistę. |
| Feedback Companion | ARM, wyjścia, ujęcia i dotychczasowe stany. | Zgoda na edycję, hasło, liczba/UUID zaznaczenia, opisy ujęć i domyślne nazwy kamer. |

### Kopiowanie tekstu bez tworzenia bloku
Kliknij źródłowe ujęcie prawym przyciskiem: Copy shot name, Copy shot description albo Copy name and description. Wklej odpowiednie pole do klikniętego ujęcia. Pojedyncze pola obsługują zwykły tekst z innych aplikacji; para używa danych KosaEdit. Unicode, akapity i pusty tekst zachowują dokładną postać. Wklejenie ma jedno Undo i zachowuje czas, wyjście, kamerę i pozostałe parametry. Zaznaczenie grupy nie rozsyła tekstu na wiele bloków. Cmd+C/V nadal kopiują całe główne ujęcie; nie dodano schowka grupy.

### Zaznaczanie i usuwanie grupy
Przeciągnij od pustego pasa ujęć w Camera lanes lub Edit track; Shift+przeciągnięcie dodaje, Shift+klik przełącza jedno ujęcie. Escape anuluje trwający prostokąt. Nagłówki, markery, reference video i gesty przesuwania/rozciągania zachowują działanie. Delete/Backspace przy fokusie timeline i Cmd+Delete usuwają zaznaczenie; menu zaznaczonego bloku oferuje Delete selected shots. Jedno Undo przywraca całą zmianę bez zmiany długości utworów i mediów. Sam wybór nie przewija. Zmiany podlegają hasłu i zgodzie na edycję przy ARM; przeciąganie bloku nadal przesuwa jedno ujęcie.

### Companion 0.3.0 i API 0.6
Zaimportuj companion-module-kosaedit-control-0.3.0.tgz; identyfikatory dotychczasowych akcji i feedbacku pozostają. Nowe akcje modułu: navigate, edit_cue i camera_default_title. Edycja tekstu rozwija zmienne Companion, pobiera aktualną tożsamość projektu/sesji dokumentu i dokładny poprzedni tekst oraz atomowo odrzuca nieaktualną zmianę. Pusty tekst świadomie czyści pole. Akcja domyślnego tytułu zmienia przyszłe nazwy REC, zachowując istniejące bloki. Edycja zachowuje zegar/media i ma jedno Undo; Save na Macu zachowuje ją w pliku. Obowiązują hasło i polityka ARM; otwieranie/zapis blokują zdalną zmianę. Nawigacja działa jak strzałki i jest blokowana przez Follow LTC/holdover oraz REC przełączeń.

Feedback dodaje editing_allowed, project_locked i cues_selected; zmienne: current_cue_notes, next_cue_notes, project_id, document_session_id, selected_cue_id, selected_cue_count i camera_N_default_shot_name. Presety obejmują kroki klatka/cięcie, bieżący/następny opis i status edycji/zaznaczenia. Nieaktualne/offline dane czyszczą wskaźniki, odrzucone polecenia nie są odtwarzane. Całe żądanie HTTP mieści teraz 2 MiB (2 097 152 bajty), przy osobnym limicie nagłówków 64 KiB. Mieści to pełne pary starej/nowej nazwy i opisu wraz ze znakami escapowanymi JSON; zbyt duże żądanie/nagłówki zwracają 413. Domyślny tytuł kamery zachowuje jeden wiersz i limit 4096 bajtów UTF-8. Nie dodano zdalnego odblokowania hasła, schowka Maca, wyboru plików, managera katalogów ani startu WAV.

### Dokumentacja i zakres kontroli
Oba podręczniki i instrukcje Companion opisują nowe gesty/skróty, dokładne ID akcji, przykłady JSON z kontrolą kontekstu, feedback i limity. Katalogi opisów 0.9.8 i wcześniejsze możliwości pozostają opisane poniżej. Wyniki regresji programowych zawiera TEST_REPORT; wydanie nie deklaruje nowych pomiarów FPS, odsłuchu ani fizycznego opóźnienia miksera. Odbiór sprzętowy pozostaje osobną próbą.

[page]

## 0.9.8 w porównaniu z 0.9.7 (29)

Projekt zyskuje listy gotowych opisów ujęć do przygotowania wskazówek dla operatorów. Kamera może korzystać z wielu wspólnych lub własnych list, a wybór wpisu kopiuje cały tekst do notatek ujęcia.

| Obszar | W 0.9.7 (29) | W 0.9.8 (30) |
| --- | --- | --- |
| Gotowe teksty | Listy nazw filtrowane według kamer. | Oddzielne listy opisów z pełnymi instrukcjami wieloliniowymi. |
| Zarządzanie biblioteką | Manager katalogów nazw. | Tworzenie, duplikowanie, usuwanie i kolejność list opisów; edycja, usuwanie i kolejność wpisów. |
| Przypisanie kamer | Przypisania list nazw. | Listy globalne, współdzielone lub bez przypisań; wiele list dla kamery. |
| Edytory ujęć | Ręczne opisy. | Menu opisów dla kamery w Add/Edit shot, Quick edit shot i Inspector, z możliwością ręcznego wpisywania. |
| Cue list | Ręczna edycja notatek. | Assign description, Edit description… z wyborem listy i menu w edytowanej komórce. |
| Zapis i wymiana | Notatki projektu i istniejące eksporty. | Biblioteka w .kosaedit; poprawne cytowanie notatek wieloliniowych CSV, także z pojedynczym LF/CR. |

[page]

### Przygotowanie i użycie biblioteki opisów

Otwórz Timeline > Manage shot description lists…, Preferences > Project lub Cameras albo przycisk managera przy notatkach ujęcia. Dodaj nazwaną listę, następnie osobny wpis przez Add description dla każdej instrukcji. Jeden wpis może zawierać akapity; podziały wierszy nie tworzą kolejnych opisów. Zmieniaj kolejność wpisów/list, duplikuj listę i przypisuj wszystkie albo wybrane kamery. Lista bez przypisań pozostaje zapisana, lecz ukryta w menu kamer.

Save lists zatwierdza cały lokalny szkic jednym Undo; Cancel go odrzuca. Wybierz wpis z menu opisu ujęcia i zatwierdź dany edytor w zwykły sposób. Kopiowany jest pełny tekst, więc późniejsza zmiana lub usunięcie katalogu zachowuje istniejące ujęcia. Ręczna edycja pozostaje dostępna; widoki operatorów i Companion korzystają ze zwykłych notatek.

Limity: 128 list, 512 opisów w liście, 80 znaków nazwy listy i 4096 znaków / 65 536 bajtów UTF-8 na opis. Puste wpisy i powtórzenia są usuwane przy zapisie. Obowiązują ochrona projektu, uprawnienia edycji przy ARM i zabezpieczenia nieaktualnego szkicu. Format projektu zachowuje schema 1; starsze pliki otwierają pustą bibliotekę opisów. CSV/EDL przenoszą treść ujęć, bez biblioteki. Wersje zdalnego API i modułu Companion pozostają dotychczasowe.

### Zakres weryfikacji

Podręczniki opisują bibliotekę i zachowują obsługę skrótów, timeline, nagrywania oraz mediów referencyjnych. Kontrole programowe i odbiór sprzętowy są rozróżnione w raporcie wydania. Generowanie dokumentów nie potwierdza fizycznych przełączeń ani odsłuchu.

[page]

## 0.9.7 (29) w porównaniu z 0.9.7 (28)

16 października 2026. Zmiany tally i aktywnego ujęcia zachowują niezmienione narzędzia oraz host timeline, setlistę i edytory nazw kamer. Mapy kamer/pasm korzystają z cache; paski przewijania są przeliczane po zmianie geometrii. Indeks pokrycia zawęża wyszukiwanie aktywnych ujęć, uwzględniając nakładanie i wyjście poza granice utworu. Wiersze kolejek ujęć/markerów operatora powstają w miarę potrzeb; niezmienione karty ograniczają przeliczanie tekstu i TC. Zachowano kolejkę wszystkich kamer i paski odliczania. Identyczne poziomy miernika audio nie publikują powtórnych powiadomień.

Częste odpytywanie ATEM pobiera Program, Preview, AUX, przejścia i tryb obrazu. Nazwy źródeł, dostępność i metadane makr są odświeżane po callbackach, połączeniu i jawnym odświeżeniu oraz kontrolnie co 5 s (co 1 s bez obsługiwanych callbacków). Wykonanie polecenia nadal sprawdza dostępność źródła. Ponowne otwarcie projektu unieważnia szkice nazw kamer z poprzedniej sesji dokumentu.

Pomiary CPU przed/po oraz regresje odświeżania opisują pracę oprogramowania, a nie wyświetlane FPS ani gwarantowane opóźnienie sprzętu. Próba fizyczna pozostaje wymagana. Zachowano poprawkę podglądu z kompilacji 28; mobilny klient operatora jest propozycją dalszego etapu.

## 0.9.7 (28) w porównaniu z 0.9.7 (27)

15 października 2026. Poprawiono usuwanie podglądu dopasowania związane ze zgłoszoną awarią po Apply matched segment. Podgląd używa AVPlayerLayer z własnymi Play/Pause, suwakiem pozycji, przewijaniem ±5 s i wyciszeniem; początkowo jest wyciszony. Odłączenie nie publikuje zmian modelu, zamknięcie pauzuje, a Apply raz czyści podgląd i kontekst. Ponowne anulowanie jest idempotentne. Zachowano obowiązkowy podgląd, jawne Apply i pojedyncze Undo.

Regresje montują gotowy podgląd i wykonują Apply przez AppStore. Ukryte okno bazowe nie odtworzyło identycznej awarii; podstawą diagnozy pozostaje rzeczywisty raport użytkownika.

## 0.9.7 (27) w porównaniu z 0.9.7 (26)

15 października 2026. Match video by audio… otrzymuje bezpośredni dostęp z Timeline, góry Reference media i nagłówka dużego podglądu wideo, obok Preferences. Nazwa modułu odpowiada zakładce; pusty projekt wyjaśnia konieczność dodania lub wybrania utworu. Algorytm, wymagany podgląd propozycji, jawne Apply i Undo pozostają zgodne z poprzednim wydaniem.

[page]

## 0.9.7 w porównaniu z 0.9.6

Wydanie dodaje HyperDeck, paski przygotowania operatora, wyszukiwanie utworu w długim wideo według dźwięku oraz wspólne Preferences. Mały edytor wraca z kamerą alternatywną, a podążanie i odświeżanie timeline wykonuje mniej powtarzalnej pracy.

| Obszar | W 0.9.6 | W 0.9.7 |
| --- | --- | --- |
| HyperDeck | Brak modułu urządzenia. | Osobny TCP 9993, odczyt stanu, transport, potwierdzany Record i jawne mapowanie odtwarzania do timeline. |
| Operator | Liczbowe odliczanie do ujęcia. | Natywny/tabletowy Cue countdown progress bar, zakres 1-120 s, domyślnie 15 s; zapis z projektem. |
| Mały edytor | Alternatywa wymagała pełnej edycji. | Dla Program Alternative camera i Ask before transition · seconds w popupie po dwukliku; domyślnie 5 s. |
| Follow | Przy wąskim pasku część sterowania trafiała do menu. | Follow pozostaje widoczny przy wszystkich szerokościach. |
| Timeline | Aktywny stan i zmiany rozmiaru mogły wykonywać zbędną pracę. | Oddzielne aktualizowanie podświetleń, ponowne użycie przygotowanych danych i rewizja tłumaczeń zamiast ich haszowania przy rysowaniu. |
| Preferences | Ustawienia i układ miały kilka wejść. | Cmd+, i Workspace > Preferences…: 18 sekcji, 4 grupy, wyszukiwanie i pełne Workspace. |
| Referencja wideo | Fragment wybierany ręcznie lub z metadanych TC. | Match video by audio proponuje zakres z porównania muzyki, z wymaganym Preview i jawnym Apply. |

[page]

### HyperDeck: świadome połączenie i follow

W Preferences > HyperDeck wpisz host i port; ustawienia, w tym szybkość/pętlę, mapowanie i interwały, można przygotować przed połączeniem. Connect pobiera model, TC, transport, nośnik i klipy. Remote control wymaga zgody urządzenia albo jawnego Enable session override. Zakres poleceń zależy od jego możliwości. Ręczny transport obejmuje Play/Pause/Stop, krok/jog, shuttle, TC i wybrany klip. Record wymaga gotowego dysku; czerwony REC oznacza potwierdzony stan nagrania, a nie samą wysłaną komendę. Disconnect nie kończy nagrania sprzętu.

Follow application timeline mapuje Application anchor frame na Deck anchor frame z offsetem; dotyczy deck timeline albo klatki wewnątrz Clip ID. Domyślna tolerancja dryfu to 8 klatek, odstęp korekt 2 s. Tryb jest jawny dla każdego połączenia, nigdy nie wysyła Record i kończy się po ręcznym transporcie, REC, rozłączeniu lub zmianie projektu. Samo otwarcie projektu nie łączy i nie uruchamia urządzenia. Konfiguracja wejść, kodeka, formatowanie/usuwanie oraz playlisty pozostają poza modułem.

### Czytelniejsze instrukcje i mały edytor

Cue countdown progress bar można wyłączyć niezależnie od Countdown. Progress look-ahead · seconds określa zakres przygotowania. Dla zakresu 15 s zielony pasek dochodzi do pełnego w chwili początku; aktywne ujęcie ma pełny czerwony pasek NOW. To przygotowanie do ujęcia, a nie pozostała długość. Natywny ekran oraz tablet używają konfiguracji projektu. All upcoming cameras zachowuje pełną kolejkę.

Dwuklik Program udostępnia Alternative camera i wyprzedzenie, domyślnie 5 s, bez przejścia do Full editor. Enter zapisuje cały szkic; Escape/Cancel go odrzuca. Bez decyzji operatora zostaje zaplanowana kamera. Preview i AUX zachowują własne funkcje bez tych pól.

### Jedne preferencje i odświeżanie timeline

Search preferences przeszukuje nazwy, tłumaczenia i słowa kluczowe. Timeline and playback zbiera widok, Follow, zoom, tory 36-120 pkt, magnes/beat/ripple oraz prędkość 0,25x-8x. Workspace jest wbudowane, Keyboard shortcuts opisuje stałe skróty, a Director ma wspólny z jego oknem suwak Timeline zoom. Switcher udostępnia Output control do M/E/AUX, nagrywanych wyjść i makr. Zapis zachowuje odpowiednie ustawienia z projektem.

Follow w pasku osi pozostaje dostępny również w wąskim oknie. Zmiana aktywnych ujęć odświeża podświetlenie oddzielnie od przygotowania geometrii. Zmiany rozmiaru ponownie używają przygotowanych danych, a rewizja tłumaczeń zastępuje pracę wykonywaną przy rysowaniu. Płynność i opóźnienie rzeczywistych wyjść nadal zależą od stanowiska; nie deklarujemy uniwersalnego procentu przyspieszenia.

[page]

### Wyszukiwanie wideo po audio z kontrolą operatora

Preferences > Match video by audio otwiera od razu rozwiniętą analizę. Wybierz utwór, muzykę i długie wideo tego samego wykonania, Audio In (s) i Analyse (s): 4-90 s, domyślnie 60 s. Analizowana jest pierwsza ścieżka audio, do sześciu godzin. LTC-only jest wykluczone; Cancel analysis przerywa odczyt/porównanie w tle. Dostępny FFmpeg może zdekodować sam dźwięk.

Similarity porządkuje propozycje, ale nie jest prawdopodobieństwem. Tentative · verify manually wymaga ręcznej oceny. Obowiązkowy Preview candidate otwiera oddzielny wyciszony player bez ruchu znacznika projektu. Dopiero Apply matched segment zapisuje fragment wideo z Undo; audio, TC i ujęcia pozostają bez zmian. Zakres jest ograniczony plikiem i utworem/audio; powtarzalne lub zbyt mało charakterystyczne nagrania mogą wymagać innej próbki. Krok analizy 32 ms nie potwierdza dokładności klatkowej. Podmiana pliku/projektu/utworu lub blokada edycji wymaga aktualnej analizy przed Apply.

Sześć PDF PL/EN opisuje obsługę i rozdziela lokalne funkcje od Companion. Moduł 0.2.0 / API 0.5 / Feedback 1 i schemat projektu 1 pozostają. Nie dodano zdalnych komend HyperDeck ani dopasowania. Wyniki oprogramowania są w TEST_REPORT_0.9.7.md; fizyczny HyperDeck/ATEM/LTC i odsłuch mają osobny plan odbioru.

[page]

## 0.9.6 w porównaniu z 0.9.5

Wydanie poprawia układ dolnych paneli LTC input i Network server, wyrównuje kafelki wyjść miksera oraz usuwa błędne uzależnienie nagrania obrazu od nieprzypisanego wejścia dźwięku.

| Obszar | W 0.9.5 | W 0.9.6 |
| --- | --- | --- |
| LTC input na dole | Układ pionowy przenosił przyciski pod timecode i zużywał wysokość panelu. | Szeroki panel rozmieszcza status/timecode i kompaktowe przyciski obok siebie; wąski panel boczny zachowuje układ pionowy. |
| Network server na dole | Pionowe sekcje zostawiały niepotrzebną pustą przestrzeń. | Szeroki panel pokazuje status serwera, adresy i przyciski w układzie poziomym; boczny pozostaje czytelny. |
| Kafelki M/E i AUX | Nazwy i ikony mogły powodować różną wysokość kafelków. | Wspólna wysokość, dwa wiersze nazwy i zarezerwowane miejsce na status; pełna nazwa w podpowiedzi. |
| Capture MOV | Brak wejścia audio blokował nagranie także wtedy, gdy potrzebny był sam obraz. | Nagranie video-only przy braku skonfigurowanego audio lub jego jawnym wyłączeniu; wybrane audio pozostaje wymagane dla zapisu A/V. |

### Panele statusu dopasowane do miejsca

Przenieś **LTC input** lub **Network server** do Bottom przez menu nagłówka albo drag. Przy szerokości od 430 pkt, lub od 320 pkt i wysokości do 180 pkt, przyciski mieszczą się obok statusu. Wąski albo wysoki panel boczny przywraca pionowy układ bez utraty funkcji. Rozmiary, położenie i zwijanie pozostają częścią konfiguracji workspace. Ustawienia szczegółowe otwiera koło zębate odpowiedniego panelu.

**Switcher status** zachowuje kafelki Program, Preview i AUX w prawej kolumnie, obok połączenia. Jednolite kafelki mają 84 pkt wysokości; dłuższa nazwa zajmuje do dwóch wierszy, a podpowiedź pokazuje całość. Wiersz ikon ma stałe miejsce również bez REC albo aktywnego przejścia. Filtr widocznych wyjść nadal jest niezależny od uprawnień Control i Record changes.

[page]

### Nagranie capture bez dźwięku

**No audio · video only** w Recorded audio channels (lub puste Capture audio input kamery/USB) wybiera sam obraz. Przycisk **Record video…** i status **Waiting for video / Recording video** identyfikują ten tryb; A/V używa **Record video + audio…**. Start wymaga aktywnego capture i jest niedostępny przy zajętym/finalizowanym zapisie. Opóźnione callbacki/wybór pliku mają ochronę sesji dokumentu.

Video-only nie oznacza utraconego audio. Jeśli wybrano źródło dźwięku, aplikacja czeka na jego prawidłowe próbki dla A/V; nie usuwa go z pliku po cichu. Dla samego obrazu wyłącz audio świadomie albo użyj źródła bez skonfigurowanego wejścia dźwięku. MOV bez dźwięku zawiera wyłącznie ścieżkę wideo. Nagranie A/V zachowuje dotychczasowe kodeki, kanały, synchronizację próbek i finalizację. Niezależne WAV/BWF oraz REC przełączeń pozostają oddzielnymi funkcjami.

Podręczniki i Companion PL/EN obejmują układ paneli i lokalny start capture. **TEST_REPORT_0.9.6.md** zapisuje regresje oprogramowania; odbiór obrazu/dźwięku na docelowej karcie pozostaje osobną próbą. Schemat projektu 1, Companion 0.2.0 / API 0.5 / Feedback 1 i zatwierdzona ikona są zachowane.

[page]

## 0.9.5 w porównaniu z 0.9.4

Wydanie dodaje niezależny zapis WAV LTC i audio, informacje utworów oraz pewniejsze wczytywanie projektu i przenoszenie paneli. Waveformy całej setlisty i start USB LTC ograniczają zbędne powtarzanie pracy.

| Obszar | W 0.9.4 | W 0.9.5 |
| --- | --- | --- |
| Nagranie odebranego LTC | Monitor i follow bez zapisu surowego sygnału do pliku. | Zapis kanału monitorowanego do wskazanego WAV 24-bit z osobnym Start/Stop. |
| Osobny dźwięk próby | Audio przypisywane do utworu albo nagrywane z MOV. | Wybrane wejście Mono/Stereo do WAV/BWF z TC pierwszej próbki i automatycznym przypisaniem użytecznych zakresów do utworów. |
| Waveformy całej setlisty | Podgląd waveformu korzystał z wybranego utworu. | Wszystkie nagrania utworów ze wspólnego cache w tle; źródłowe WAV-y LTC są wykluczone. |
| Informacje utworu | Nazwa, czas i BPM. | Zapisany opis wielowierszowy i osiem etykiet kolorystycznych; opis w konfigurowanych ekranach realizacji. |
| Puste tory referencji | Timeline mógł pokazywać prośbę o dodanie wideo. | Brak komunikatu dla utworu bez wideo; stan zakresu przypisanego klipu pozostaje. |
| Przeciąganie paneli | Nakładki lub opóźnione upuszczenie mogły zgubić ruch. | Natywny uchwyt/tytuł, wstawianie przed/za i anulowanie przy zmianie dokumentu. |
| Zwijanie paneli | Układ nagłówka mógł zmniejszyć wysokość przycisku. | Stały obszar 30 × 28 pkt w panelach zadokowanych i osobnych oknach. |
| Wczytanie projektu | Stary timeline mógł pozostać przy podobnej geometrii/rewizji. | Przebudowa timeline każdego dokumentu i odrzucenie starych zdarzeń zegara/REC. |
| Nowy projekt | Początkowym projektem mógł być koncert demo. | 10 kamer, brak utworów i włączony mikser wirtualny. |
| USB Follow LTC | Start mógł ponownie otwierać działający monitor; powiadomienia startowe mogły go przerwać. | Ponowne użycie zweryfikowanego monitora/kodu i pominięcie powiadomień bez zmiany rzeczywistego formatu. |
| Nawigacja setlisty | Wybór podczas odtwarzania nie zawsze przenosił wskaźnik. | Dwuklik lub Go to song przenosi do początku podczas odtwarzania wewnętrznego z zachowaniem J/K/L. |

[page]

### Dwa WAV niezależne od REC przełączeń

W **Audio file recording** przycisk **Record received LTC…** zapisuje rzeczywiste próbki aktywnego monitora LTC. Wskaż nową ścieżkę, potwierdź odbiór, zatrzymaj i poczekaj na Recording saved. Działa przy samym monitorze bez Follow LTC i ARM. Surowy sygnał zawiera kod; ten zapis nie kieruje go do odtwarzacza referencji.

**Record audio + timecode…** korzysta z osobno wybranego wejścia, pierwszego kanału i układu Mono/Stereo. Początek i koniec można ustawić niezależnie od zapisu przełączeń Program, Preview i AUX. Pierwsza próbka sprzętu jest kotwiczona względem zegara realizacji. **bext TimeReference** zapisuje jej adres próbkowy, iXML fps/DF/zegar, a opis BWF nazwy projektu/utworu. Status pokazuje First sample TC i źródło zegara.

WAV używa rzeczywistej częstotliwości wejścia, PCM 24-bit i RIFF/RF64 dla długich nagrań. Nagranie muzyczne ma **`.wav.clock-events.json`** ze zmianami czasu/zegara; ciągły plik zachowuje pierwotny TC początku. Współrzędne próbek zdarzeń wspierają automatyczne dopasowanie po finalizacji; nie tworzy to sztucznych przerw w oryginale. Istniejące WAV/sidecar nie są nadpisywane. Wyjście czeka na zamknięcie wejścia i finalizację; błąd zachowuje przyjęty fragment i przyczynę.

### Nagranie audio na właściwym TC

**Automatically place finished audio by timecode** jest domyślnie włączone. Odcinki naprzód 1x powiązane z próbkami są przecinane z zakresami piosenek i zapisują In/Out linkowanych klipów; pusta setlista tworzy utwory z nazwy pliku. Obsługiwany jest podział przez północ. Istniejące audio pozostaje do jawnego **Replace audio in selected song**; **Place recorded audio** przypisuje ostatnie źródło później, jeśli automatyka była wyłączona. Wynik pokazuje pominięte, zewnętrzne i niejednoznaczne fragmenty, w tym pauzę, wstecz i inne szybkości. Utwór ma obecnie jeden zakres; kolejne jego próby wymagają ręcznego wyboru In/Out.

WAV pozostaje niezależny od REC miksera. Blokada edycji, REC lub operacja dokumentu opóźnia kolejkę FIFO. Współrzędne oczekujące i ostatnie źródło zapisują się z ustawieniami projektu i wracają po otwarciu; zwykłe wyjście domyka plik oraz dozwolone przypisanie przed Save. New/Open wymaga zakończenia zapisu i dopasowania. **Audio timeline start TC / Audio Source In / Out / Apply audio placement** pozwalają skorygować zakres lokalnie. Retiming może przesuwać położenie audio, zachowując zakres oryginału. Waveform i player używają tego samego przypisania.

### Opisy, kolory i wszystkie waveformy

W **Setlist manager > Song description / Song color label** dodaj opis i etykietę, potem Save song. Opis obsługuje akapity do 10000 znaków. Wybór: brak koloru oraz czerwony, pomarańczowy, żółty, zielony, turkusowy, niebieski, fioletowy, różowy. Save/Undo/duplikowanie zachowują dane. Kropki identyfikują utwory; Whole setlist koloruje nagłówki i podkreślenia bez zmiany czasu.

Sekcje bieżącego utworu w Operator, Director i na tablecie pokazują opis zgodnie z **Show song descriptions**. Pełna kolejka All upcoming cameras pozostaje dostępna. Podpowiedzi nagłówków timeline zawierają opis. Waveformy wszystkich utworów są odczytywane w tle; współdzielony wynik jest ponownie używany dla tego samego pliku, a zmiana projektu anuluje stare odczyty. Źródłowy LTC nie staje się muzyką.

[page]

### Zmiana projektu i obsługa układu

Każdy wczytany dokument ma nową sesję, również gdy dzieli ID projektu z innym plikiem. Zawartość i etykiety natywnego timeline są przebudowywane; poprzednie zdarzenia zegara i odcinki REC nie zmieniają nowego projektu. Nowa realizacja ma 10 kamer bez utworów; dodaj/importuj utwór przed ujęciami. Otwieranie ostatniego projektu nadal jest dostępne.

Panel można chwycić za natywny uchwyt lub tytuł. Upuszczenie przed/za drugim panelem określa kolejność; poziome grupy używają lewej/prawej strony. Puste doki pozostają celami. Anulowane przeciągnięcia i zdarzenia starego dokumentu nie przestawiają przywróconego układu. Większe zwijanie/rozwijanie zachowuje pełny obszar 30 × 28 pkt.

### Start Follow i świadomy skok do utworu

Follow LTC używa działającego monitora tego samego urządzenia/kanału/formatu i ostatniego kodu. Niegroźne powiadomienie startowe USB nie resetuje wejścia, jeśli jego parametry nie zmieniły się rzeczywiście. Odłączenie i zmiana formatu nadal zgłaszają błąd. To poprawka ścieżki wymagającej wielu kliknięć; odbiór Scarlett Solo/2i2 4th generation pozostaje do wykonania.

Dwuklik w krótkiej setliście albo Setlist manager, lub **Go to song**, przenosi do początku przy trwającym wewnętrznym odtwarzaniu i zachowaniu szybkości J/K/L. LTC LOCK/holdover, REC przełączeń oraz oczekujące operacje pliku zachowują blokady ręcznej nawigacji. Utwór bez reference video nie pokazuje komunikatu o braku klipu na timeline.

Podręczniki i Companion w obu językach opisują lokalny WAV i różnicę względem **record-start / record-stop**. **TEST_REPORT_0.9.5.md** zapisuje testy oprogramowania; fizyczny ATEM/LTC/Scarlett/SSL, odsłuch i długie nagrania mają osobny odbiór. Schemat projektu 1, Companion 0.2.0 / API 0.5 / Feedback 1 pozostają bez zmian.

[page]

## 0.9.4 w porównaniu z 0.9.3

Główny pasek udostępnia bezpośrednie sterowanie synchronizacją LTC oraz czytelniejszy status zapisu przełączeń. Panel miksera pokazuje kafelki wyjść obok sterowania połączeniem, a import wielu WAV-ów LTC uwzględnia kolejność timecodu.

| Obszar | W 0.9.3 | W 0.9.4 |
| --- | --- | --- |
| Synchronizacja LTC | Follow LTC uruchamiano w panelu wejścia lub ustawieniach. | LTC LOCK jest obok ARM i pokazuje włączenie synchronizacji. Monitorowanie wejścia i obecność sygnału pozostają osobne. |
| REC przełączeń | Pasek mógł pokazać nieaktualny stan przy asynchronicznym starcie/stopie. | Polecenie zapisu jest śledzone do pasującego potwierdzenia; opóźniony starszy status nie nadpisuje zaakceptowanego stanu. |
| Układ statusu miksera | Kafelki wyjść były pod przyciskami połączenia. | Sterowanie i diagnostyka są po lewej, kafelki po prawej; kolumny mają niezależne pionowe oraz wspólne poziome przewijanie w wąskim panelu. |
| Import wielu WAV-ów LTC | Nowe utwory dodawano w kolejności wyboru plików. | Gotowy podgląd uwzględnia odczytany LTC; zaakceptowane utwory uwzględniają końcowy, edytowany początek. Ręczna kolejność wcześniejszej setlisty pozostaje. |

### LTC bezpośrednio w pasku realizacji

Użyj **LTC LOCK** obok ARM, aby włączyć lub zatrzymać dotychczasowy tryb Follow LTC. Przycisk wskazuje włączenie prowadzenia zegara przez LTC, a nie samą obecność sygnału na wejściu audio. ON (WŁ.) ma zielone tło i zamkniętą kłódkę, OFF (WYŁ.) ciemne tło i otwartą. ON obejmuje oczekiwanie i holdover bez deklarowania obecności poprawnego LTC. Przyjmowany timecode i szczegółowe stany oczekiwania, lock oraz holdover nadal są w LTC input. Start i stop synchronizacji rozbrajają automatykę; sprawdź pozycję przed ARM. Sam monitor wejścia nadal pozwala na ręczne sterowanie odtwarzaniem.

### Potwierdzony status nagrywania przełączeń

Górny **REC** zapisuje odczytane przełączenia miksera jako ujęcia timeline. ON (NAGR. WŁ.) ma czerwone tło, OFF (NAGR. WYŁ.) ciemne, a Pending (Oczekiwanie) oznacza niepotwierdzone polecenie: start pozostaje ciemny, stop czerwony do najnowszego potwierdzenia. Jego stan pozostaje niezależny od nagrywania obrazu i dźwięku capture. Start i stop oczekują na pasujące potwierdzenie wewnętrznego silnika zapisu; wcześniejszy status z kolejki nie jest traktowany jako wynik nowego polecenia. Wybór tras zapisu, domyślne nazwy ujęć i domknięcie ostatniego odcinka zachowują dotychczasowe działanie.

[page]

### Wyjścia miksera obok sterowania

Kafelki Program, Preview i AUX są w prawej kolumnie Switcher status, obok sterowania połączeniem i diagnostyki. Każda kolumna przewija się pionowo osobno. W wąskim panelu działa poziome przewijanie, zamiast przenoszenia wyjść pod przyciski. Powiększ lub wydziel panel do okna, aby uzyskać szeroki podgląd. Filtry kafelków, uprawnienia sterowania i trasy zapisu pozostają niezależne.

### Kolejność timecodu podczas importu utworów

Po zakończeniu całej analizy poprawnie odczytane wiersze WAV są układane według odczytanego LTC; błędne pozostają widoczne. Podgląd nie przeskakuje w trakcie analizy. Import układa nową paczkę według każdego **końcowego Start timecode**, także po ręcznej edycji, i dopisuje ją do istniejącej setlisty jako jeden Undo. Ręcznie ułożone wcześniejsze utwory nie są globalnie sortowane ani przesuwane. Równe końcowe początki nadal powodują błąd kolizji. Pierwotna informacja o LTC pozostaje bez zmian, a pliki LTC nie są odtwarzane.

Pełne podręczniki i instrukcje Companion zostały zaktualizowane w obu językach. **TEST_REPORT_0.9.4.md** opisuje sprawdzenia programowe; odbiór fizycznego ATEM, wejścia LTC i odsłuchu pozostaje osobny. Schemat projektu 1, Companion 0.2.0 / API 0.5 / Feedback 1 pozostają bez zmian.

[page]

## 0.9.3 w porównaniu z 0.9.2

Utwory można tworzyć z plików WAV zawierających nagrany sygnał LTC. Osobne nagranie muzyki lub próby można przypisać do każdej piosenki i odsłuchiwać przy zachowaniu obrazu referencyjnego wideo.

| Obszar | W 0.9.2 | W 0.9.3 |
| --- | --- | --- |
| Tworzenie utworów z LTC | Nazwę i timecode wpisywano w Setlist manager. | Skanowanie jednego lub kilku WAV LTC offline; nazwy z plików, podgląd/edycja i zatwierdzenie całej paczki jednym Undo. |
| Źródło czasu | Dostępne były monitor wejścia LTC i metadane TC wideo. | Odczyt LTC z próbek audio, wyliczenie TC początku pliku z pozycji próbki oraz zapis informacji o pochodzeniu czasu. |
| Muzyka razem z wideo | Osobny plik audio dawał falę; odsłuch korzystał przede wszystkim z wideo. | Obraz pozostaje, a Automatic, Song audio lub Video audio wybiera jedno źródło odsłuchu dla utworu. |
| Zapis projektu | Link audio i ustawienia odtwarzania zapisywały się. | Zapisywane są źródło LTC, nagranie muzyki i wybór odsłuchu utworu; pliki pozostają linkami. |

### Import czasu bez odsłuchiwania LTC

Wybierz **Import songs from LTC WAV…**, wskaż pliki WAV oraz opcje fps/kanału projektu, a następnie uruchom skanowanie w tle z możliwością anulowania. Sprawdź odczytany początek, długość oraz **Song name** przygotowaną z nazwy pliku. Nazwy zmienisz przed zatwierdzeniem i później w Setlist manager. Błędny/nieciągły LTC, niejednoznaczność, nakładanie zakresów i przekroczenie doby TC wymagają poprawy przed przyjęciem całej paczki. Błąd lub Cancel nie dodaje części setlisty.

**WAV z LTC nie jest muzyką i ten import nigdy nie przypisuje go do odtwarzacza referencyjnego.** Ścieżka pliku i odczytany czas opisują pochodzenie utworu. Do odsłuchu dodaj osobne nagranie. Import nie uruchamia zegara, Follow LTC ani ARM.

[page]

### Nagranie przypisane do istniejącej piosenki

Wybierz utwór i użyj **Attach audio recording…**. Plik zaczyna się od zera przy początku TC utworu, bez zmiany jego nazwy, zakresu, ujęć ani fragmentu wideo. Dodanie, relink i usunięcie zachowują oryginał na dysku. Automatic korzysta najpierw z przypisanego nagrania; Song audio recording oraz Reference video audio wskazują wyłącznie dane źródło. Obraz może zostać widoczny, gdy odsłuch pochodzi z osobnego nagrania.

Obowiązują dotychczasowe mute, volume, wybór wyjścia, J/K/L i szybkość. Ciągłe natywne audio utrzymuje wybraną szybkość bez okresowych seeków od driftu; dźwięk wstecz pozostaje wyciszony. Status lokalnie pokazuje gotowość źródła i błędy pliku. Pozostają ochrona edycji, REC próby i kontrola aktualności projektu/utworu. Zapisz Cmd+S; zatwierdzona edycja projektu ma Undo.

Podręczniki i instrukcje Companion opisują lokalne przepływy pracy. **TEST_REPORT_0.9.3.md** zawiera weryfikację programową; odsłuch przez SSL 2+/głośniki MacBooka oraz próba produkcyjna LTC pozostają osobnymi etapami. Schemat projektu 1, Companion 0.2.0 / API 0.5 / Feedback 1 pozostają bez zmian.

[page]

## 0.9.2 w porównaniu z 0.9.1

Kamery otrzymują własną domyślną nazwę ujęcia, dzięki której zapis przełączeń miksera tworzy czytelne kafelki od razu podczas próby.

| Obszar | W 0.9.1 | W 0.9.2 |
| --- | --- | --- |
| Tytuł nagranego ujęcia | Każdy blok otrzymywał stały tytuł **Rehearsal take**. | Osobny domyślny tytuł dla każdej kamery; puste ustawienie używa jej aktualnej nazwy. |
| Wprowadzanie nazwy | Nazwy ujęć można było wybierać przy edycji bloku. | Domyślny tytuł REC można wpisać ręcznie albo wybrać z list projektu pasujących do kamery. |
| Zapis projektu | Brak osobnego tytułu nagrania przy kamerze. | Tytuł zapisuje się przy kamerze w .kosaedit. Starszy projekt dostaje pustą wartość, więc nowe bloki używają nazwy kamery. |

### Ustawienie nazwy i użycie podczas próby

Otwórz **Settings > Cameras / Ustawienia > Kamery** albo sekcję **Recorded shot names** w panelu **Output control**. Wybierz **Default shot name / Domyślną nazwę ujęcia**. **Enter lub Save** zapisuje cały szkic; **Escape** anuluje go. Opróżnij pole albo wybierz **Use camera name / Użyj nazwy kamery** w menu list, a następnie zatwierdź, aby znów używać nazwy kamery. Tekst jest jednoliniowy, ma usuwane skrajne spacje i limit 4096 bajtów UTF-8.

REC używa zatwierdzonego tytułu przy tworzeniu bloku dla każdego wybranego **Program, Preview i AUX**, także przy Stop REC domykającym ostatni odcinek. Zmiana podczas REC może objąć jeszcze otwarty odcinek. Istniejące ujęcia pozostają bez zmian. Zapisz projekt, aby zachować ustawienie.

### Niezależność i ochrona edycji

Domyślny tytuł nie zmienia nazwy kamery, wejścia miksera ani nazwy pliku Capture. Import nazw z Companion zachowuje własny tytuł; tylko pusty domyślny tytuł korzysta z nowej nazwy kamery. Tę zmianę metadanych można zatwierdzać podczas ARM lub REC w odblokowanym projekcie. Jeden zapis tworzy jeden Undo bez ponownego uruchamiania odtwarzacza lub konfiguracji wyjść. Nieaktualny szkic nie nadpisuje zmienionej kamery ani innego projektu.

Podręczniki i instrukcje Companion PL/EN zostały uzupełnione. Regresje opisuje **TEST_REPORT_0.9.2.md**; próby sprzętowe pozostają osobnym etapem. Schemat projektu to nadal 1, moduł Companion 0.2.0 / API 0.5 / Feedback 1.

[page]

## 0.9.1 w porównaniu z 0.9.0

Wydanie usprawnia dwie codzienne czynności na timeline: przycinanie Q/W przy dodanym reference video oraz zmianę typowych parametrów ujęcia bez otwierania dużego okna.

| Obszar | W 0.9.0 | W 0.9.1 |
| --- | --- | --- |
| Q/W i wideo | Ripple mogło zmienić segment wideo, a operacja wewnątrz niego była odrzucana. | Wideo nie uczestniczy w ripple: jego plik, proxy, metadane, In/Out i pozycja pozostają bez zmian. Ujęcia i markery nadal zamykają wybrany czas. |
| Długość utworu z wideo | Ripple wszystkich wyjść skracało utwór. | Początek i długość utworu z wideo pozostają stałe, także przy dodatkowym pliku audio. |
| Dwuklik ujęcia | Otwierał pełne okno Edit shot. | Otwiera mały edytor przy bloku z nazwą, opisem, kamerą, wyjściem, początkiem i długością. |

### Q/W przy stałej referencji

Nie trzeba odłączać reference video przed edycją ujęć. **Q** nadal usuwa czas od poprzedniej granicy ujęć do wskaźnika, a **W** od wskaźnika do następnej. W zakresie **All outputs in this song** przesuwają ujęcia oraz markery, zachowując całe przypisanie wideo i zakres utworu. Dotyczy to także starego `videoPath`, brakującego pliku oraz MXF bez odczytanego timecodu. Zwykła walidacja projektu nadal obowiązuje.

Bez wideo pozostaje wcześniejsze skracanie utworu i blokada globalnego ripple dla samego audio. **Selected output only** zachowuje długość, markery, inne wyjścia i media. **Option-Q/W** nadal przycina bez zamykania czasu.

### Mały edytor przy ujęciu

**Dwuklik** korpusu, krawędzi lub ujęcia w gęstym podglądzie otwiera **Quick edit shot**. Wybierz nazwę z listy lub wpisz ręcznie. **Save shot / Enter** zatwierdza cały szkic jako jeden Undo. **Shift-Enter / Option-Enter** dodaje wiersz opisu. **Escape, Cancel, X lub kliknięcie poza oknem** odrzuca szkic; wyjście z pola go nie zapisuje. **Full editor…** przenosi szkic do pełnego edytora bez zapisywania.

Dokładne umieszczanie nadal odrzuca kolizję tego samego wyjścia i respektuje granice TC, ARM oraz blokadę projektu. Nieaktualny szkic nie nadpisze zmienionego ujęcia ani innego projektu. Dwuklik ujęcia innego utworu nie przesuwa zegara realizacji.

### Dokumentacja i weryfikacja

Podręczniki PL/EN opisują nowe zachowanie i zawierają rzeczywisty obraz małego edytora oraz diagram stałej referencji. Szczegóły regresji zawiera **TEST_REPORT_0.9.1.md**. Testy programowe korzystają z odizolowanych projektów i adapterów; nie są próbą z fizycznym ATEM, LTC lub capture. Schemat projektu pozostaje 1, Companion 0.2.0 / API 0.5 / Feedback 1.

[page]

## 0.9.0 w porównaniu z 0.8.5

Historyczny opis wydania 0.9.0. Zasady Q/W z reference video zmieniły się w 0.9.1, jak opisano wcześniej.

Wydanie rozbudowuje widoki, edycję timeline, wirtualny mikser, nagrywanie capture i blokadę edycji hasłem. Zachowano optymalizacje audio i myszy.

| Obszar | W 0.8.5 | W 0.9.0 |
| --- | --- | --- |
| Widoki monitorów | W większości stałe sekcje i osobne preferencje widoku. | Widoczność, kolejność sekcji, zakres kamer, pola ujęć, skala tekstu i timeline reżysera zapisują się dla projektu. |
| Edycja timeline | Przesuwanie w poziomie i przycinanie krawędzi. | Zmiana kamery przeciągnięciem pionowym, magnes do wskaźnika, Q/W i Option-Q/W, kopiowanie ujęć oraz Cmd-N. |
| Nagrywanie capture | Jeden profil nagrania i mniej limitów oraz diagnostyki. | H.264, HEVC lub ProRes 422, jakość, kanały audio, zapas dysku, timeout sygnału, limit czasu i rozdzielczość USB/kamery. |
| Wirtualny mikser | Stała liczba wyjść. | 1–4 M/E i 0–64 AUX w projekcie. Wyświetlanie, uprawnienia sterowania i monitoring próby pozostają osobne. |

### Edycja timeline i skróty

Kliknij timeline, żeby przekazać mu fokus klawiatury. W **Torach kamer / Camera lanes** przeciągnięcie środka ujęcia w pionie zmienia kamerę, a ruch w poziomie zmienia czas. Wyjście pozostaje takie samo. Obie krawędzie nadal zmieniają długość. **Magnes do wskaźnika / Playhead snap** działa niezależnie od magnesu do sąsiednich ujęć. Zatwierdzony gest tworzy jeden Undo; Escape go anuluje.

**Q** usuwa zakres od poprzedniej granicy montażowej do wskaźnika, a **W** od wskaźnika do następnej granicy. Wybierz **Wszystkie wyjścia w tym utworze / All outputs in this song** albo **Tylko wybrane wyjście / Selected output only**. Pierwszy tryb przesuwa ujęcia i markery oraz skraca utwór. Kolejne utwory zachowują absolutne timecody. Drugi tryb pozostawia długość utworu, markery i inne wyjścia. **Option-Q / Option-W** przycinają bez zamykania powstałej przerwy. Rozróżnienie ripple i zwykłego trimu odpowiada dokumentacji Adobe Premiere Pro.

**Cmd-C / Cmd-V** kopiują ujęcie z metadanymi i wklejają nową kopię przy wskaźniku, w tym samym projekcie. Kolizja lub pozycja poza utworem blokuje wklejenie. Pola tekstowe zachowują zwykły schowek. **Cmd-N** otwiera nowe ujęcie, **Cmd-Shift-N** nowy projekt. ARM domyślnie blokuje edycję; opcja edycji na żywo pozwala zmienić tę zasadę. Q/W i nawigacja odtwarzania dodatkowo wymagają zatrzymania śledzenia LTC i REC próby. Blokada hasłem zawsze uniemożliwia edycję projektu.

Dwuklik nazwy lub opisu w **Inspectorze**, **Edit shot** lub **Cue list**: Enter zapisuje, Escape anuluje. Listy nazw projektu i kamer pozostają dostępne.

[page]

## Widoki monitorów, nagrywanie i ochrona projektu

### Operator i reżyser

**Ustawienia > Widoki operatora i reżysera / Settings > Operator and director views** sterują widocznością i kolejnością sekcji oddzielnie dla obu ról. Operator może oglądać kolejkę wybranej kamery albo **Wszystkie nadchodzące kamery / All upcoming cameras**. Nazwa, opis, wyjście, początkowy timecode i odliczanie mają osobne przełączniki. Presety, skala tekstu i limit liczby ujęć ułatwiają konfigurację. Reżyser wybiera styl timeline, całą setlistę i wysokość torów. Zapisana konfiguracja dotyczy widoków natywnych oraz strony operatora w przeglądarce; jawny wybór kamery lub wszystkich kamer w przeglądarce nadpisuje domyślny zakres.

### Capture i zarządzanie wyjściami

Opcje capture wybierają kodek i jakość wideo, układ audio, minimalny zapas dysku, timeout sygnału i limit czasu nagrania. Kamery i wejścia USB obsługują tryb domyślny urządzenia, 720p lub 1080p, jeśli urządzenie je udostępnia. Po zmianie rozdzielczości uruchom capture ponownie. DeckLink korzysta z wykrytego formatu SDI/HDMI. Status nagrania pokazuje rozdzielczość, kodek, kanały, częstotliwość audio, zapisane bajty, wolny dysk i kolejkę enkodera. Przeciążenie i błędy timestampów są zgłaszane; utrata sygnału, limit czasu lub próg dysku kończą poprawnie zapisany fragment, jeśli jest to możliwe. Sprawdź plik przed wykorzystaniem go w realizacji.

**Wirtualny mikser / Virtual switcher** ma konfigurowalną liczbę M/E i AUX i dotyczy wyłącznie próby. Istniejące wyjścia zachowują routing, a nowe zaczynają od BLACK. **Wyświetlane wyjścia miksera / Displayed switcher outputs** wybierają kafelki Program, Preview i AUX bez zmiany uprawnień sterowania ani wyjść rejestrowanych przez REC próby. Przyciski minimalizowania i maksymalizowania/przywracania głównego okna mają większy obszar trafienia.

### Hasło i zgodność

**Ustawienia > Ochrona projektu / Settings > Project protection** ustawia hasło edycji. Przycisk kłódki i **Cmd-Option-L** blokują projekt albo otwierają odblokowanie. Projekt z hasłem otwiera się zablokowany. Wynik sprawdzania hasła z wcześniejszego projektu lub sesji nie odblokuje bieżącego projektu. Odtwarzanie, LTC, widoki monitorów i sterowanie mikserem pozostają dostępne. Przed blokowaniem zatrzymaj REC próby.

**Jest to blokada edycji w aplikacji, a nie szyfrowanie pliku.** Dane projektu i zapisane tokeny dostępu pozostają czytelne w pliku. Starsza aplikacja lub ręczna edycja pliku może ominąć blokadę. Aplikacja nie odzyskuje hasła. Przed włączeniem ochrony zachowaj kopię projektu.

Schemat projektu pozostaje 1; Companion pozostaje 0.2.0 / API 0.5 / Feedback 1. Nowe podręczniki PL/EN opisują cały obecny interfejs oraz zawierają diagramy, przykłady i obrazy z prywatnego projektu demonstracyjnego.

### Zakres weryfikacji

Wyniki i zakres regresji programowych opisuje **TEST_REPORT_0.9.0.md**. Testy używają osobnych preferencji, adapterów testowych i syntetycznego wideo/audio; nie sterują realizacją użytkownika. Nadal wymagane są próby z fizycznym ATEM, LTC i capture oraz odsłuch na SSL 2+ lub głośnikach MacBooka. Ripple nie usuwa wnętrza pojedynczego klipu reference video, ponieważ wymagałoby to podziału medium. Osobna ścieżka audio utworu także nie obsługuje globalnego ripple. W tych przypadkach użyj zakresu pojedynczego wyjścia lub zwykłego trimu. Nie deklarujemy niezaimplementowanego PTZ ani współpracy w chmurze.

[page]

## 0.8.5 względem 0.8.4

Naprawiono brak reakcji ujęć na przeciąganie przy małym powiększeniu timeline. Poprzednie testy wywoływały uchwyty bezpośrednio i nie wykryły ograniczenia pełnego widoku. Nowe testy przechodzą przez całe okno i kolejkę zdarzeń aplikacji.

| Obszar | W 0.8.4 | W 0.8.5 |
| --- | --- | --- |
| Edycja przy oddaleniu | Poniżej 4 px/s widok wyłączał gesty także na szerokich blokach. | Rzadki timeline zachowuje edytowalne bloki przy każdej skali, także Fit. |
| Przeciąganie | Środek korzystał z osobnego gestu SwiftUI. | Środek i obie krawędzie mają natywne przechwytywanie myszy. |
| Gęsty timeline | Ograniczenie liczby kontrolek zależało od zoomu. | Wspólny budżet 256 bloków; zaznaczenie może dodać jeden blok. |

### Obsługa timeline

Przeciągnij prawą krawędź, aby zmienić koniec, lewą, aby zmienić początek, albo środek, aby przesunąć ujęcie. Jeden Undo cofa całą zatwierdzoną zmianę. Magnes, granice utworu, minimum jednej klatki, niezależność Program/Preview/AUX i blokada edycji przy ARM pozostają dostępne. Escape anuluje gest.

Przy gęstym podglądzie kliknij ujęcie, aby udostępnić uchwyt. Bardzo krótki blok ma prawy uchwyt; przybliżenie ułatwia edycję lewej krawędzi. Poprawiono również rozpoznawanie kliknięcia i fokusu J/K/L oraz strzałek w natywnym oknie.

### Pozostałe poprawki i wydajność

- Analiza waveform korzysta z Accelerate: w pomiarze 180 s, 4 kanały, 48 kHz średnio **89,72 → 24,39 ms**, czyli **3,68x szybciej**, z identycznymi szczytami. Dotyczy obliczania waveform, nie odsłuchu fizycznego.
- Spóźnione metadane mediów i potwierdzenie usunięcia kamery nie zmieniają innego projektu.
- Okno alternatywnej kamery aktualizuje nazwę ujęcia, zachowując wybór i czas przejścia.
- Widok operatora usuwa stare tally po zatrzymaniu publikacji danych. Timeout obejmuje także treść odpowiedzi JSON.

Przetestowano pełne ścieżki myszy w Camera lanes, Edit track i całej setliście, przy 25, 3,75 i 0,1 px/s, oraz moduły zegara, projektów, mediów, sieci i interfejsu. Szczegółowe wyniki i granice weryfikacji: **TEST_REPORT_0.8.5.md**. Testów sprzętowych i odsłuchu SSL 2+/MacBooka nie wykonano. Schemat projektu i mechanizm ciągłego audio 0.8.3 pozostają zachowane.

[page]

## 0.8.4 względem 0.8.3

Historyczne wydanie usprawniało zmianę długości ujęć myszką, korzystało z ostatniej zaakceptowanej ikony i dołączało dziennik zmian w obu językach. Ograniczenie edycji przy oddaleniu usunięto w 0.8.5. Kolejne strony porównują również 0.8.3 z 0.8.2.

| Obszar | W 0.8.3 | W 0.8.4 |
| --- | --- | --- |
| Krawędzie ujęcia | Wąski uchwyt tylko po prawej; trudny do trafienia przy krótkich ujęciach. | Uchwyty początku i końca, szerszy obszar myszy, kursor zmiany rozmiaru i bieżący podgląd długości. |
| Podgląd zmiany | Nowa szerokość była centrowana w starej ramce bloku. | Zmiana zachowuje właściwy punkt zakotwiczenia ujęcia. |
| Zatwierdzanie | Gest korzystał z danych zapamiętanych na początku. | Przy puszczeniu myszy ponownie sprawdzane są projekt, ujęcie, blokada edycji i kolizje. |

### Zmiana długości myszką

- Przeciągnij **prawą krawędź**, aby zmienić koniec i długość, zachowując początek ujęcia.
- Przeciągnij **lewą krawędź**, aby zmienić początek i długość, zachowując koniec ujęcia.
- Przeciągnij **środek bloku**, aby przesunąć całe ujęcie bez zmiany długości.

Podczas przeciągania widoczny jest podgląd długości w klatkach i timecodzie. Magnes i opcjonalne przyciąganie do rytmu pozostają dostępne. Ujęcie ma co najmniej jedną klatkę; krawędź zatrzymuje się na granicy utworu lub sąsiedniego ujęcia tego samego wyjścia. Program, Preview i poszczególne AUX zachowują niezależne zakresy.

Zmiana myszką nie wydłuża utworu i nie przesuwa kolejnych piosenek. Do przedłużenia utworu użyj jawnej długości w **Inspector** lub **Add/Edit shot**. W krótkim bloku widoczny jest tylko prawy uchwyt. Przybliż **+**; jeśli blok nadal jest zbyt wąski, wydłuż go prawą krawędzią albo edytuj początek w Inspector. Widok całej realizacji również wymaga przybliżenia do edycji krawędzi. Escape anuluje przeciąganie krawędzi. Blokada edycji przy ARM nadal obowiązuje. Zatwierdzona zmiana tworzy jeden krok Undo.

### Ikona i dokumentacja

Pakiet używa ostatniego wygenerowanego obrazu: czerwonego znaku 3D na grafitowym kaflu, w zaakceptowanym wariancie zmniejszenia o około 10%. Budowanie aplikacji eksportuje z tego obrazu komplet rozdzielczości ICNS i przypisuje ikonę do pakietu macOS.

**Documentation > Dziennik zmian / Changelog** otwiera dołączony PDF PL albo EN. Companion pozostaje **0.2.0 / API 0.5 / Feedback 1**. Format projektu i dotychczasowe funkcje odtwarzania są zachowane.

[page]

## 0.8.3 względem 0.8.2: audio

Zmiany odpowiadają na powtarzalne przerwy odsłuchu materiału referencyjnego, zgłaszane na SSL 2+ i głośnikach MacBooka. Poprawiono sterowanie odtwarzaczem; fizyczny odsłuch nie był częścią testów programowych.

| Obszar | W 0.8.2 | W 0.8.3 |
| --- | --- | --- |
| Ciągłe odtwarzanie | Łagodna korekta tempa doganiała zegar realizacji. | Odtwarzacz utrzymuje wybraną szybkość; sam dryft nie zmienia tempa. |
| Buforowanie | Chwilowe tempo 0 mogło powodować ponawianie polecenia startu. | Ostatnie polecenie jest pamiętane osobno dla odtwarzacza; oczekiwanie nie ponawia go cyklicznie. |
| Obróbka dźwięku | Algorytm spectral, przygotowywany przy wczytaniu. | Algorytm timeDomain, również ustawiany raz na materiał. |
| Podglądy wideo | Natywne kontrolki mogły sterować playerem niezależnie. | Mały i duży podgląd korzystają z transportu aplikacji oraz J/K/L. |

### Działanie podczas realizacji

Przy zwykłym natywnym odtwarzaniu 1x player zachowuje 1x. Ta sama zasada obowiązuje przy innych wybranych prędkościach oraz **Follow LTC**. Różnica względem zegara pozostaje widoczna jako **Reference offset**. **Resync reference** wyrównuje materiał jednorazowo na żądanie operatora, bez zmiany zegara realizacji i sterowania mikserem.

Start, zmiana kierunku, ręczne przewinięcie, rzeczywisty skok TC i granice fragmentu nadal ustawiają lub zatrzymują podgląd. **K** anuluje także oczekujące wznowienie podczas buforowania. Wymiana playera lub rzeczywista zmiana wyjścia audio resetują zapamiętane polecenie. Wstecz dźwięk pozostaje wyciszony; kodek bez obsługi szybkiego natywnego odtwarzania używa wyciszonego podglądu klatek.

Zachowano miks wszystkich ścieżek audio. Algorytm timeDomain utrzymuje wysokość dźwięku przy obsługiwanych natywnych prędkościach. J/K/L nadal ma zakres do **8x**, zgodnie z wcześniejszym wydaniem.

### Co wykazały testy

Dwa scenariusze po **180 symulowanych sekund**, z jitterem o okresie 2 i 5 sekund, wykazały **0 seeków i 1 początkowe polecenie tempa** na scenariusz. Sprawdzono także 60 sekund oczekiwania i powrotu po buforowaniu. Dekodowanie offline materiału Sony FX6 potwierdziło ciągłość 30 sekund każdego z czterech kanałów oraz poprawny miks.

To dowody dotyczące sterowania playerem i zdekodowanych danych. Nie potwierdzają całkowitego usunięcia zacięć na fizycznym wyjściu. Przed próbą odsłuchaj kilka minut przy 1x na każdym używanym urządzeniu, a potem sprawdź pauzę, przewinięcie i Resync.

[page]

## 0.8.3 względem 0.8.2: ujęcia

### Dokładna długość zamiast ograniczania wpisu

Wartość **1.853** widoczna wcześniej w Inspector nie była stałym limitem aplikacji. Podczas pisania liczba była od razu przycinana do dostępnego zakresu. Pole **Duration · frames** przechowuje teraz cały wpis i zatwierdza go dopiero po Enter albo opuszczeniu pola.

| Czynność | W 0.8.2 | W 0.8.3 |
| --- | --- | --- |
| Wpisanie długiego ujęcia | Edycja mogła zatrzymywać się na dostępnym zakresie. | Można wpisać np. 10000 lub 12000 klatek; cyfry nie zmieniają projektu przed zatwierdzeniem. |
| Koniec poza utworem | Edycja długości była przycinana do końca utworu. | Jawna długość może przedłużyć własny utwór, jeśli pozwalają na to granice i kolizje. |
| Konflikt na wyjściu | Zmiana mogła zostać po cichu skrócona. | Dokładny zapis zgłasza błąd i zachowuje dotychczasowe czasy. |

Wpisuj klatki **bez separatorów**, np. **10000**, zamiast **10.000**. Add/Edit shot zapisuje tę samą dokładną długość. Jeden Undo przywraca razem długość ujęcia i jego utworu. Media, markery oraz pozycje kolejnych utworów pozostają zachowane.

Przy **Auto scene** nie można przekroczyć początku następnego utworu; zawsze obowiązuje koniec doby TC. Kolizja dotyczy tego samego wyjścia, także między różnymi kamerami. Jawne **Replace this time range** nadal może przycinać lub dzielić bloki. **Until next cut / Set duration to song end** korzystają z dotychczasowego końca utworu.

### Ikona dodana w 0.8.3

Własna ikona wykorzystuje dostarczony czerwony znak, efekt 3D, grafitowy zaokrąglony kafel i wycentrowanie. Ostatecznie wybrano wariant zmniejszenia o około 10% względem pierwszej zaakceptowanej wersji 3D. Skalowanie generatywne jest przybliżone; oryginalny obraz zachowano. Wersja 0.8.4 używa tego samego ostatniego obrazu.

### Zakres weryfikacji i zgodność

W 0.8.3 zaliczono **758 kontroli programowych**: Core 275, stan aplikacji 160, natywny interfejs 290 i audio offline 33. Trzy pominięte interakcje UI są poza sumą. Nie wykonano odsłuchu SSL 2+/MacBooka ani testu live ATEM, LTC lub capture.

Listy nazw ujęć przypisane do kamer, zoom/Fit, J/K/L do 8x, ustawienia projektów i Companion są funkcjami zachowanymi z wcześniejszych wersji. Nie są nowościami 0.8.3 ani 0.8.4. Aktualizacja nie zmienia schematu projektu.

Źródła porównania: **CHANGES_0.8.4.md**, **CHANGES_0.8.3.md**, **CHANGES_0.8.2.md** oraz raporty **TEST_REPORT_0.8.4.md** i **TEST_REPORT_0.8.3.md** w katalogu docs projektu. Raporty rozdzielają testy oprogramowania od odbioru sprzętowego.

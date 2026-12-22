# KosaEdit — wymagania i stan realizacji

Stan dokumentu: 15 października 2026. Nazwa robocza: **KosaEdit**.

Celem jest natywna aplikacja dla Maca z Apple Silicon, która przygotowuje realizację koncertu lub streamingu, odbiera rzeczywisty LTC przez kartę audio i przełącza wyjścia miksera według bloków ujęć na osi czasu. Projekt ma być przydatny także w innych rodzajach realizacji. Punktem odniesienia jest [LiveEdit](https://liveedit.app/), przede wszystkim organizacja timeline’u oraz różne widoki dla realizatora i operatorów.

Wszystkie wymagania zaakceptowane w rozmowie pozostają zakresem docelowym. Kolejność wdrożenia nie oznacza rezygnacji z funkcji. Obecne źródła są pierwszą wersją rozwojową; obecność funkcji w kodzie nie oznacza potwierdzonej poprawności na urządzeniach ani gotowości koncertowej. Próby fizycznego zestawu opisuje [ACCEPTANCE.md](ACCEPTANCE.md).

## Znaczenie statusów

| Status | Znaczenie |
| --- | --- |
| Kod | Funkcja ma implementację w obecnych źródłach. Wymaga odbioru użytkowego i — tam, gdzie dotyczy — próby ze sprzętem. |
| Częściowo | Istnieje część rozwiązania, lecz zaakceptowany zakres jest szerszy. |
| Plan | Wymaganie zachowane w zakresie; obecna wersja go jeszcze nie realizuje. |
| Warunek odbioru | Wymaga pomiaru lub decyzji na rzeczywistym zestawie, której testy programowe nie zastępują. |

## Ustalenia z 39 odpowiedzi

Numeracja odpowiada pytaniom z rozmowy, aby każdą odpowiedź można było prześledzić.

| Nr | Zaakceptowane wymaganie | Stan i granice obecnej wersji |
| --- | --- | --- |
| 1 | Głównie koncerty i streaming; przydatność w różnych realizacjach. | **Częściowo:** projekt, setlista, ręczna realizacja i automatyka są ogólne. Uniwersalność trzeba potwierdzić w różnych scenariuszach pracy. |
| 2 | ATEM Constellation 4K z aktualnym firmware; różne modele ATEM, później inne marki mikserów. | **Częściowo:** adapter oficjalnego ATEM SDK odczytuje możliwości podłączonego modelu. Brak potwierdzonej macierzy kompatybilności sprzętu i adapterów innych marek. W odbiorze zapisujemy dokładny wariant Constellation, wersję firmware i SDK. |
| 3 | Jeden aktywny mikser jednocześnie. | **Kod:** jedna sesja połączenia ATEM. |
| 4 | Zwykle 10 kamer, do 40; także playback, grafika, plansze i BLACK. | **Kod:** nazwane, kolorowe źródła z mapowaniem na identyfikatory wejść SDK, także źródła wewnętrzne dostępne w mikserze. Nie każde źródło jest dostępne na każdym M/E/AUX; sprawdza to adapter. Test 40 źródeł pozostaje warunkiem odbioru. |
| 5 | Program, Preview, dodatkowe M/E i AUX. | **Kod:** osobna trasa na ujęciu: Program/Preview + numer M/E albo numer AUX. Niezależne trasy mogą mieć ujęcia w tym samym czasie. |
| 6 | Wybór źródła na wyjściu; dodatkowo PTZ. | **Częściowo:** wybór źródła jest wdrożony. Pozycje PTZ, ruchy, prędkości i adaptery kamer są w planie. Potrzebne będą modele kamer i protokoły. |
| 7 | Tylko Mac z Apple Silicon. | **Kod:** natywna aplikacja Swift/SwiftUI, minimalny deklarowany macOS 14. Obsługa Intela nie jest wymaganiem. |
| 8 | Dostęp do ATEM-a i karty audio do prób. | **Warunek odbioru:** użytkownik ma sprzęt; żadne próby fizyczne nie zostały zastąpione symulacją. |
| 9 | Sygnał LTC ze sprzętowego generatora. | **Kod:** dekoder audio LTC oraz znaczniki czasu początku odebranej klatki. Dokładny model i ustawienia generatora zapisujemy w protokole prób. |
| 10 | SSL 2+; wybór urządzenia i kanału audio. | **Kod:** lista urządzeń wejściowych Core Audio, wybór kanału, wskaźnik poziomu; użycie wybranego urządzenia bez zmiany domyślnego wejścia Maca. Odbiór SSL 2+ pozostaje do sprawdzenia fizycznie. |
| 11 | Format timecode’u wybierany dla projektu. | **Kod:** 24, 25, 29,97 NDF, 29,97 DF i 30 fps. 29,97 używa szybkości 30000/1001; oznaczenia DF mają walidację pomijanych numerów klatek. Inne szybkości wymagają rozszerzenia. |
| 12 | Rzeczywiste adresy timecode’u. | **Kod:** bloki, markery i sceny mają absolutne numery klatek oraz zapis HH:MM:SS:FF/HH:MM:SS;FF. |
| 13 | Osobne zakresy LTC utworów albo ciągły LTC całego koncertu. | **Kod:** wiele scen z absolutnym początkiem i długością. Przy powtarzających się adresach LTC należy wyłączyć automatyczny wybór scen i wybierać utwór ręcznie. Pojedynczą scenę/ujęcie przechodzące przez północ obecnie dzielimy na dwie części. |
| 14 | Dokładność jednej klatki oraz wyprzedzenie/opóźnienie. | **Częściowo / warunek odbioru:** silnik planuje na całkowitych numerach klatek i ma offset w klatkach; dodatni offset wysyła polecenie wcześniej. Dokładność obrazu na Programie wymaga pomiaru i kalibracji całego toru LTC–Mac–sieć–mikser. Nie jest jeszcze gwarantowana. |
| 15 | Wiele zalet LiveEdit; szczególnie widoki dla operatorów. | **Częściowo:** oddzielne okno operatora i strona WWW w LAN; timeline kamer, ścieżka realizacji i lista ujęć. Dalsze dopracowanie układów według prób użytkownika. |
| 16 | Wybór różnych widoków zamiast jednego wymuszonego układu. | **Kod:** widok ścieżek kamer, sekwencji realizacji, listy ujęć oraz widok operatora. |
| 17 | Ujęcia jako bloki z początkiem i długością. | **Kod:** źródło, początek, liczba klatek, przejście, trasa, tytuł, notatki i włączenie/wyłączenie na każdym bloku. |
| 18 | Przeciąganie, wpisywanie LTC, skróty i nagrywanie ręcznej realizacji podczas próby. | **Częściowo:** przesuwanie/zmiana długości bloków, pola timecode’u, skróty dodawania i sterowania; nagrywanie wybranych tras Program, Preview i AUX z niezależnymi zakresami. Nagrany blok zastępuje nakładające się bloki tej samej trasy, zachowując resztę. Rozbudowana edycja klawiaturą pozostaje w planie. |
| 19 | Wszystkie przejścia, osobny rodzaj i długość dla ujęcia. | **Częściowo:** CUT, MIX, DIP, WIPE, DVE i STINGER w modelu i adapterze; możliwości sprawdzane dla konkretnego M/E. Program obsługuje przejścia, Preview/AUX wykonują bezpośredni wybór źródła. Własne parametry WIPE/DVE/STINGER oraz przygotowanie mediów stingerów wymagają rozszerzenia; obecnie korzystają z ustawień miksera. |
| 20 | Bardzo ważne opisy dla operatorów. | **Kod:** wielowierszowe notatki, nazwa ujęcia, nazwa źródła i operatora; opisy w widoku lokalnym i WWW z odliczaniem do ujęcia. |
| 21 | Markery, części utworu, tekst, BPM/takty, przyciąganie do klatek i rytmu. | **Częściowo:** markery z nazwami, BPM, siatka uderzeń i przyciąganie do uderzeń; edycja zapisuje całkowite klatki. Dedykowana ścieżka tekstu, metrum, numeracja taktów, zmiany tempa i synchronizacja tekstu są w planie. Tekst można obecnie wpisać w notatkach. |
| 22 | Setlista; wybór utworu ręcznie albo automatycznie z LTC. | **Kod:** lista scen, ręczna zmiana i opcja automatycznej selekcji po adresie LTC. Automatyczne sceny nie mogą tworzyć kolidujących ujęć na tej samej trasie. |
| 23 | Import i eksport timeline’ów. | **Częściowo:** projekt JSON, CSV KosaEdit i ograniczony CMX3600 EDL. Natywne projekty LiveEdit, pełny interchange Premiere/Resolve oraz inne formaty wymagają osobnych adapterów i materiałów przykładowych. Obsługi nie deklarujemy na podstawie samego rozszerzenia pliku. |
| 24 | Jawne uzbrojenie przyciskiem, skrótem i po sieci. | **Kod:** ARM/DISARM, skróty, HTTP/OSC/MIDI. Wykrycie LTC nie uzbraja samoczynnie automatyki. Uzbrojenie/wznowienie sprawdza poprawność projektu. |
| 25 | Ręczne przejęcie: pauza albo powrót przy następnym ujęciu. | **Kod:** Pause automation, Resume at next cue, Follow timeline. Detekcja ręcznych zmian sprzętowych dotyczy Programu; pełne śledzenie ręcznych zmian Preview/AUX jest w planie. |
| 26 | Po zaniku LTC kontynuacja zegarem wewnętrznym; po powrocie wybór LTC albo zegara wewnętrznego. | **Kod:** timeout, holdover bez limitu lub z limitem, powrót automatyczny, decyzja operatora albo pozostanie na zegarze wewnętrznym. Utrata sygnału i decyzje mają komunikaty w logu. Scenariusze powrotu po przekroczeniu limitu są obowiązkowym testem sprzętowym. |
| 27 | Informacja o skoku/cofnięciu/pętli; decyzja operatora albo automatyczny skok do przypisanego ujęcia. | **Kod:** polityka Require operator/Chase timeline. Skok wysyła wyłącznie stan docelowej pozycji, bez odtwarzania wszystkich miniętych poleceń. Normalne przejście doby jest odróżniane od seek. Szczegółowe wybory dla zatrzymania/cofania/pętli oddzielnie wymagają dalszego dopracowania. |
| 28 | Wybór zachowania przed początkiem, w przerwach i po końcu. | **Częściowo:** wspólna polityka Hold current source/BLACK. Oddzielne ustawienia początku, każdej przerwy i końca oraz dowolna wskazana plansza/źródło są w planie. |
| 29 | Połączenie z ATEM: ręczne albo automatyczne wznowienie, zależnie od ustawienia. | **Kod:** utrata połączenia wstrzymuje polecenia; opcja ponownego łączenia i powrotu automatyki albo ręczna decyzja operatora. Zachowanie podczas trwającego przejścia wymaga prób. |
| 30 | Edycja podczas automatyki oraz możliwość jej blokowania. | **Kod:** ustawienie Allow editing while armed. Błędna edycja, np. nakładające się ujęcia jednej trasy, wstrzymuje silnik zamiast wysyłać niejednoznaczne polecenia. Undo/redo oraz walidacja projektu. |
| 31 | Timeline dla makr, keyerów, SuperSource, audio i nagrywania. | **Częściowo:** ręczne/zdalne makra ATEM i opcjonalne makro na początku bloku. Makro jest wykonywane raz, tylko na dokładnej klatce początku; arm/seek w środku nie powtarza efektów ubocznych. Bezpośrednie akcje keyerów/SuperSource/audio/nagrywania oraz ich osobne ścieżki są w planie; makro sprzętowe nie jest odpowiednikiem pełnego edytora tych akcji. |
| 32 | Referencyjne audio z falą, referencyjne wideo i odtwarzanie. | **Kod:** lokalne ścieżki mediów, obliczanie fali audio i odtwarzacz AVPlayer. Jednoczesne reference video i osobne audio utworu korzystają z niezależnych odtwarzaczy i wspólnego zegara; operator wybiera jedno źródło odsłuchu. Dokładność synchronizacji i płynność na sprzęcie wymagają prób fizycznych. |
| 33 | Podgląd Programu lub multiview przez UltraStudio Recorder 3G Thunderbolt. | **Kod / warunek odbioru:** natywny adapter DeckLink/UltraStudio, podgląd obrazu, wybór urządzenia, SDI/HDMI, trybu i start/stop. Podgląd wymaga fizycznego wyjścia miksera do karty i kompatybilnego formatu sygnału. Karta 3G nie służy do przechwytywania 4K. Odbiór urządzenia pozostaje do wykonania. |
| 34 | Próba bez miksera: symulowany LTC, przesuwanie pozycji i wskazanie kamery. | **Kod:** zegar wewnętrzny, seek, wirtualne wyjścia M/E/AUX, oznaczenia aktywnych bloków i źródła na Programie. Domyślnie uruchamiany jest tryb próby. |
| 35 | Stream Deck, MIDI, OSC, Companion; drugi ekran i tablety w LAN. | **Częściowo:** HTTP dla Companion/Stream Deck, OSC z tokenem, MIDI Note On, osobne okno operatora, strona operatora filtrowana kamerą. Dedykowany plugin Stream Deck/Companion, tally na przyciskach, dowolne mapowania MIDI i rozbudowane układy operatorów są w planie. |
| 36 | Pierwsza wersja offline; docelowo funkcje online. | **Częściowo:** lokalne projekty i LAN bez konta/chmury. Internetowa współpraca, synchronizacja projektu, role użytkowników i historia wersji są w planie. Portowanie wszystkich mediów razem z projektem też wymaga rozszerzenia. |
| 37 | Język angielski i polski, tryb ciemny, jeden monitor realizatora. | **Częściowo:** ciemny układ i przełącznik EN/PL; podstawowe etykiety przetłumaczone, wiele formularzy/komunikatów pozostaje angielskich. Pełna lokalizacja i dopracowanie ergonomii pojedynczego ekranu pozostają w zakresie. |
| 38 | Nazwa KosaEdit; prywatna praca zawodowa, możliwe późniejsze udostępnienie. | **Kod / plan:** nazwa używana w aplikacji. Podpis Developer ID, notaryzacja, instalator, aktualizacje i zasady dystrybucji będą potrzebne przed udostępnieniem innym realizatorom. |
| 39 | Wszystkie wymienione funkcje; brak sztywnego terminu; sprawdzenie w pracy na różnych realizacjach. | **Zakres zachowany:** obecna wersja jest punktem startowym, a nie zamknięciem całego wymagania. Odbiór etapowy według ACCEPTANCE.md, następnie iteracje z rzeczywistych prób i realizacji. |

## Zasady obecnej automatyki

- Obliczenia pozycji ujęć i adresów timecode’u używają całkowitych klatek. Szybkość zegara wynika z wybranego fps; NDF i DF to różne sposoby numerowania klatek przy tej samej szybkości 29,97.
- Początek bloku jest włączony, koniec wyłączony: ujęcie obowiązuje w przedziale `[start, end)`. Dwa sąsiadujące bloki jednej trasy mogą spotykać się dokładnie na tej samej klatce.
- Jedna trasa nie może mieć jednocześnie dwóch aktywnych bloków. Równoległe bloki różnych M/E/Preview/AUX są dozwolone.
- Uzbrojenie w środku utworu ustawia źródła przypisane aktualnej pozycji. Kolejne ticki nie powtarzają tego samego zdarzenia. Seek rozpoczyna nowy przebieg; pominięte ujęcia nie są odtwarzane seriami.
- Silnik wytwarza polecenia niezależnie od rysowania interfejsu. Adapter sprzętowy sprawdza rzeczywiste możliwości danego miksera przed wysłaniem polecenia.
- BLACK to źródło miksera o identyfikatorze 0. Program, Preview i AUX mogą mieć różne zestawy dostępnych źródeł.
- Wieloklatkowe przejście dotyczy Programu danego M/E. Na Preview i AUX stosujemy CUT, ponieważ te trasy wybierają źródło bez takiego przejścia.
- Notatka „NOW” oznacza aktualny blok timeline’u. Źródło faktycznie na antenie wynika ze stanu miksera; po ręcznym przejęciu te dwa stany mogą się różnić.

## Projekty i interchange

Projekt `.kosaedit` jest JSON-em ze schematem wersji 1, zapisuje źródła, sceny, ujęcia, markery, ścieżki mediów i ustawienia. Zapis jest atomowy; nieznany numer schematu i niepoprawne zakresy są odrzucane. Media są obecnie referencjami do lokalnych plików, nie archiwum projektu z mediami.

CSV służy do wymiany ujęć: adres i długość, identyfikatory źródła/wejścia, rodzaj i długość przejścia, trasa z numerem, tytuł, wielowierszowe notatki, stan enabled, fps i opcjonalny macro_index liczony od 0. Stare CSV bez macro_index są przyjmowane jako ujęcia bez makra. Indeksy M/E/AUX w pliku są numerowane od 1. Import zastępuje ujęcia wybranej sceny, tworzy nowe identyfikatory bloków oraz sprawdza fps i mapowanie źródeł. Markery i media nie są częścią CSV.

CMX3600 jest ograniczony do jednego Programu M/E 1, wideo, CUT i MIX. Export obsługuje maksymalnie 999 wydarzeń, a MIX zapisuje parę wydarzeń CMX. FCM musi odpowiadać projektowi; gdy plik nie zapisuje konkretnego fps NDF, obowiązuje fps projektu. Reel `Cxxxxxxx` oznacza identyfikator źródła KosaEdit; inne nazwy wymagają jawnego mapowania w API importu. Interfejs nie ma jeszcze edytora takiego mapowania. Timecode źródłowego klipu nie steruje kamerą na żywo. Pozostałe trasy, przejścia, akcje makr i nieobsługiwane wiersze są jawnie odrzucane. Wymiana z konkretnym programem montażowym wymaga testu rzeczywistego pliku.

## Sterowanie i widoki w sieci

Obecna sieć operatorów to LAN. Serwer HTTP domyślnie korzysta z portu 8088, OSC z UDP 9000. Token jest wymagany do odczytu stanu i sterowania. Jeden token daje oba uprawnienia; oddzielne role „tylko podgląd” i „sterowanie” są przyszłym rozszerzeniem.

Widok WWW pozwala wybrać kamerę, zobaczyć opis, odliczanie i stan synchronizacji. Parametr `camera=2` wybiera CAM 2; `control=1` pokazuje przyciski sterowania. Drugie okno operatora na Macu nie wymaga sieci.

Komendy: `arm`, `disarm`, `resume`, `play`, `stop`, `camera`, `macro`, `next`. HTTP zwraca przyjęcie żądania; potwierdzenie wykonania wynika ze stanu/logu i miksera. Indeks makra w API jest liczony od 0. MIDI: Note On 0–39 wybiera źródła 1–40, 60 ARM, 61 DISARM, 62 PLAY, 63 STOP, 64 RESUME, 65 następny utwór; velocity 0 jest ignorowane. Własny edytor mapowań nie jest jeszcze wdrożony.

## Kolejne etapy bez usuwania wymagań

1. **Odbiór istniejącego toru:** fizyczny ATEM, SSL 2+, generator LTC i UltraStudio; pomiary offsetu, zaniku i powrotu synchronizacji, ręczne przejęcie, długi test koncertowy.
2. **Pełna automatyka wydarzeń:** osobne ścieżki wydarzeń, bezpośrednie akcje keyerów/SuperSource/audio/nagrywania, konfiguracja przejść, osobne zasady początku/przerw/końca i nagrywanie różnych tras.
3. **Praca realizatora i operatorów:** tekst utworu, takty/metrum/tempo, pełne PL/EN, układy operatorów, tally, dedykowane integracje i lepsza edycja klawiaturą.
4. **PTZ i kolejne miksery:** sprzętowe adaptery, możliwości urządzeń, presety/ruchy kamer oraz testy zgodności konkretnych modeli.
5. **Przenoszenie i współpraca:** pakiet projektu z mediami, bardziej kompletne formaty wymiany, funkcje online, wersjonowanie i role, a następnie dystrybucja aplikacji.

Przed realizacją etapów sprzętowych potrzebne będą: dokładny wariant ATEM-a, model generatora LTC, tryby obrazu używane w pracy, modele/protokoły PTZ oraz przykładowe pliki eksportowane z używanych programów montażowych. Brak tych informacji nie wstrzymuje rozwijania obecnych funkcji.

## Rozszerzenie 0.4

Kafelki statusu pokazują wszystkie odczytane wyjścia. Projekt ma niezależne listy tras do sterowania oraz zapisu zmian. Warstwa wykonująca polecenia wymusza zgody także dla wejścia sieciowego i anuluje oczekujące polecenia przy ich zmianie. Pozostałe wyjścia służą do podglądu. Przejścia AUTO wymagają obu tras M/E; makra mogą wyjść poza ten zakres i wymagają osobnego zezwolenia.

Wdrożono lokalne nagrywanie capture wraz z audio do MOV (H.264/PCM), obsługę embedded audio DeckLink oraz jawny wybór wejścia audio dla Mac/USB. Zapis zachowuje wspólne znaczniki czasu i ma ograniczone bufory oraz obsługę błędów. Zakończenie programu czeka na domknięcie pliku. Osadzanie LTC projektu w ścieżce timecode pliku pozostaje do rozbudowy. Odbiór fizyczny i pomiar dokładności REC przy cyklicznym odczycie ATEM nie są zastępowane testami programowymi.


## Stan realizacji w 0.9.5 (24)

Wdrożone: konfigurowalne role operatora/reżysera, kolejka wszystkich kamer, edycja czasu i kamer myszą z niezależnym snap do wskaźnika, Q/W oraz Option-Q/W, schowek ujęć, Cmd-N nowe ujęcie, szybka edycja nazw/opisów, ochrona edycji hasłem, większe przyciski okna, wirtualny mikser 1–4 M/E / 0–64 AUX, wybór widocznych kafelków oraz kodeki/kanały/rozdzielczość/limity nagrywania capture. Dwuklik ujęcia na timeline otwiera mały edytor przy miejscu kliknięcia; Enter zapisuje wszystkie pola jednym Undo, Escape lub klik poza nim anuluje, a przycisk pełnego edytora przenosi szkic. Skróty, rzeczywiste zachowanie i konfigurację opisują pełne podręczniki PL/EN w output/pdf.

Każda kamera ma zapisywaną w projekcie domyślną nazwę nowego ujęcia nagranego z miksera. Pole jest w ustawieniach kamer i w Output control; dopuszcza ręczną nazwę lub wybór z przypisanych list. Puste pole używa aktualnej nazwy kamery. Nazwa dotyczy nowych bloków REC na Program/Preview/AUX, także końcowego odcinka; istniejące ujęcia nie zmieniają się. Edycja jest bezpieczną zmianą metadanych podczas ARM/REC z zachowaniem hasła i Undo/Redo.

Hasło jest blokadą edycji aplikacji i nie szyfruje pliku projektu. Kolejne utwory zachowują absolutny TC po ripple. Q/W ignorują przypisane reference video: przy edycji wszystkich wyjść zachowują długość utworu, pozycję, In/Out, metadane i proxy wideo, także przy przypisanym osobnym audio. Dla utworu wyłącznie z osobnym audio nadal dostępny jest zakres pojedynczego wyjścia albo zwykły trim. PTZ oraz chmura/współpraca online pozostają planem. Wyniki regresji i próby z realnym sprzętem oddziela TEST_REPORT_0.9.5.md.


**Import utworów z audio LTC (0.9.3):** pliki WAV zawierające wyłącznie LTC są analizowane strumieniowo w tle, według fps projektu, z wyborem kanału, postępem i anulowaniem. Nazwa pochodzi z pliku i może zostać zmieniona razem z TC i długością w podglądzie. Import do 128 plików tworzy jedną zmianę Undo, sprawdza kolizje oraz ciągłość sygnału i nie przypisuje LTC jako medium odsłuchowego. Opis źródła zachowuje kanał, parametry próbkowania i oryginalny TC w projekcie. BWF/iXML nie zastępuje dekodowania sygnału w tym importerze.

**Osobny dźwięk utworu (0.9.3):** nagranie przypisuje się w managerze setlisty lub Reference media, a jego plik i źródło odsłuchu zapisują się z projektem. Wybór automatyczny preferuje przypisane audio; jawny wybór pozwala słuchać audio utworu lub wideo. Głośność, wyjście, mute i JKL są wspólne, źródła nie sumują się. Plik zaczyna się od aktualnego początku utworu i nie ma osobnego In/Out; zmiana początku utworu przesuwa odsłuch. Brak pliku wymaga relinku; domyślnie audio pozostaje wyciszone. Jednoczesne odtwarzanie audio/wideo jest zaimplementowane; fizyczna akceptacja na SSL 2+ i głośnikach Maca pozostaje do odsłuchu użytkownika.


**Statusy i porządek importu (0.9.4):** górny LTC LOCK włącza/wyłącza istniejące Follow LTC niezależnie od monitorowania wejścia; WŁ./WYŁ. pokazuje aktywność tego trybu, a status sygnału pozostaje osobny. REC pokazuje potwierdzony zapis przełączeń i oczekiwanie na zmianę, z ochroną przed starszym odczytem po nowym START/STOP. Kafelki statusu wyjść są w osobnej kolumnie obok informacji/przycisków połączenia, z przewijaniem obu kolumn i poziomym dostępem przy małej szerokości. Pliki WAV w importerze są układane według odczytanego LTC, a nowe utwory po zatwierdzeniu według własnego czasu startu. Istniejąca ręczna kolejność setlisty pozostaje taka sama.

**Nagrywanie audio i LTC (0.9.5):** otrzymywany kanał LTC można zapisać do wskazanego WAV. Osobny zapis audio ma niezależne Start/Stop, wybór wejścia i mono/pary stereo. Natywna częstotliwość próbkowania karty, PCM24, BWF/iXML z TC pierwszej próbki i metadanymi projektu/utworu, przejście do RF64 dla dużych plików. Skoki/zmiany zegara mają dziennik JSON; metadane pierwszej próbki pozostają stałe. Plików nie nadpisuje się. Podmiana projektu i zamknięcie aplikacji domykają zapisy. Follow LTC wykorzystuje już otwarte poprawne wejście oraz świeży odczyt zamiast ponownego otwierania Scarlett; wymaga odbioru na realnej karcie 4. generacji.

**Projekty i setlista (0.9.5):** nowy projekt ma dziesięć kamer, zero utworów i włączony wirtualny mikser. Sesja dokumentu wymusza odświeżenie timeline i odrzucenie spóźnionych zdarzeń, także przy ponownym otwarciu tego samego UUID. Opisy i osiem kolorów utworów zapisują się w projekcie. Wszystkie waveformy setlisty dekoduje wspólny szeregowy cache w tle, z budżetem około 4 MiB. Opis bieżącego utworu ma własny przełącznik w konfiguracji widoków operatora/reżysera; działa także na tablecie. Dwuklik setlisty i „Go to song” działają przy ręcznym odtwarzaniu, zachowując prędkość JKL; LTC LOCK, zapis przełączeń i zajęte I/O blokują skok. Brak przypisanego wideo nie wyświetla komunikatu na timeline.

**Panele (0.9.5):** natywny uchwyt i tytuł inicjują drag&drop; przyciski pozostają klikalne. Wstawianie przed/za sąsiadem działa w dockach i grupach osobnych okien. Anulowana lub stara sesja drag nie zmienia nowo wczytanego układu. Przyciski zwijania mają obszar 30×28punktów.

**Automatyczne dopasowanie audio do TC (0.9.5):** niezależne nagranie oprócz metadanych BWF otrzymuje po zakończeniu przypisanie do utworów. Zakres In/Out i absolutna pozycja klipu zapewniają prawidłowe odtwarzanie i waveform także przy rozpoczęciu w środku utworu lub jednym WAV obejmującym wiele utworów. Pusta setlista tworzy utwory z nazwy pliku. Dopasowanie dotyczy prawidłowo zlokalizowanych w próbkach fragmentów 1× w przód; pozostałe fragmenty i konflikty mają raport. Istniejącego osobnego audio nie nadpisuje się bez jawnego zastąpienia wybranego utworu. Dopasowanie korzysta z jednego Undo i czeka na odblokowanie edycji. Offsety i opcja automatycznego dopasowania zapisują się z projektem.

## Poprawki 0.9.6 (25)

LTC input i Network server mają adaptacyjny układ dla szerokich dolnych paneli oraz wąskich bocznych docków. Kafelki Program/Preview/AUX używają tej samej wysokości, zachowując sygnalizację REC i przejścia. Capture obsługuje MOV bez audio, jeśli wejście dźwięku nie jest wybrane lub operator jawnie wybierze No audio · video only; wybrana ścieżka audio pozostaje wymagana dla zapisu A/V. Odbiór sprzętowy nagrywania pozostaje w planie prób.

## Rozszerzenia 0.9.7 (26)

HyperDeck Extreme ma moduł IP z transportem, potwierdzonym REC, klipami, TC, przewijaniem i opcjonalnym Follow timeline. Konfiguracja projektu obejmuje mapowanie timeline/klipu i korekty dryftu; połączenie, REC oraz aktywność Follow wymagają działania operatora w każdej sesji. Otwieranie innego projektu rozłącza poprzedni pokład. Próba z rzeczywistym HyperDeckiem pozostaje warunkiem odbioru.

Widok operatora lokalny i WWW pokazuje konfigurowalny pasek czasu do ujęcia, również przy kolejce wszystkich kamer. Alternatywna kamera i wyprzedzenie zapytania są dostępne w szybkim edytorze, a Follow jest stale dostępny w wąskim timeline. Zmiana aktywnego ujęcia aktualizuje lokalne dekoracje; zmiany rozmiaru są łączone, zachowując końcowy widok. Test z 20 tysiącami ujęć potwierdza brak przebudów całego viewportu przy 80 zmianach aktywnego ujęcia. Pomiar nie stanowi gwarancji FPS ani opóźnienia fizycznego miksera.

Dopasowanie wideo według nagrania utworu analizuje dźwięk w tle, pokazuje kandydatów i wymaga zatwierdzenia po wyciszonym podglądzie. Przechowuje ograniczony cache, umożliwia anulowanie i tworzy jedną zmianę Undo. Rzeczywiste MOV/WAV użytkownika dały zgodny, lecz niepewny wynik 00:04:00.992. Różnice mikrofonów, pogłos i dryft mogą wymagać ręcznej korekty; 32-milisekundowa siatka analizy nie gwarantuje synchronizacji do klatki.

Preferences / ⌘, łączą 18 sekcji ustawień z wyszukiwaniem EN/PL. Zachowano konfigurację urządzeń, mediów, sieci, widoków i paneli; dodano centralne ustawienia timeline, skróty, HyperDeck i dopasowanie audio. Wysokość rzędów głównego timeline 36–120 punktów zapisuje się w projekcie niezależnie od widoku reżysera.


## Rozszerzenie 0.9.9 - wybór ujęć i Companion

- Menu kontekstowe ujęcia kopiuje/wkleja oddzielnie nazwę, opis albo dokładną parę; sama treść pozostaje niezależna od czasów i wyjść. Zwykły tekst jest akceptowany dla pojedynczego pola.
- Zaznaczanie prostokątem od pustego miejsca torów, Shift+klik oraz dodające Shift+przeciągnięcie działa w Camera lanes i Edit track, również przy Whole setlist i gęstym widoku. Usunięcie wyboru to jeden krok Undo, z zachowaniem ochrony edycji i własnych klawiszy pól tekstowych.
- Companion 0.3.0 / API 0.6: nawigacja klatka/cięcie, zdalna edycja tekstów ujęć i domyślnych nazw REC kamer; zwrotne wskazania uprawnień, blokady, wyboru i opisów. Polecenia edycji sprawdzają projekt, sesję dokumentu i oczekiwany poprzedni tekst.


## Rozszerzenie 0.9.10 - źródła wewnętrzne podczas REC

Zapis przełączeń Program/Preview/AUX zachowuje każde użyte źródło zgłoszone przez mikser, także SuperSource i Media Player. Brakujące przypisanie jest tworzone automatycznie jako kamera razem z pierwszym ukończonym, pasującym do utworu blokiem. Kolejne użycia tego samego fizycznego input ID używają tej kamery. Istniejące nazwy i domyślne tytuły REC pozostają nadrzędne; przypisanie i blok zapisują się w projekcie i wspólnej historii Undo. Samo podłączenie miksera nie importuje nieużywanych źródeł. Nieznane ID bez deskryptora lub zapis spoza utworów nie tworzą osieroconej kamery.


## Rozszerzenie 0.10.0 - szybkie opisywanie timeline

Zaakceptowane siedem narzędzi: paleta wyszukiwania list/ulubionych/ostatnich wyborów przypisanych do kamery; opisywanie kolejnych ujęć z fokusem w polu i bez seek; atomowa zbiorcza nazwa/opis z jednym Undo i wyborem wszystkich ujęć kamery w utworze; kreator Subject/Shot size/Movement/Notes z własnymi bankami; ulubione per kamera ze slotami 1-9, lokalnymi skrótami i Companion; kopiowanie wcześniejszego opisu tej kamery/utworu; kolejka braku opisu, nazw roboczych i ręcznych flag z postępem.

Dane bibliotek, historii i flag stanowią opcjonalne rozszerzenie schema 1. Stare projekty otrzymują wartości domyślne. Edycja opisów i jej Undo/Redo nie resetują transportu ani odtwarzaczy. Panele mają model niezależny od aktualizacji zegara; Companion utrzymuje projekcję bibliotek/kolejki według rewizji projektu. API 0.7/moduł 0.4.0 zachowują poprzednie akcje, limity HTTP i reguły ochrony dokumentu. Zdalna edycja wymaga bieżącej sesji i oczekiwanej poprzedniej treści, a nawigacja kolejki zmienia tylko zaznaczenie.

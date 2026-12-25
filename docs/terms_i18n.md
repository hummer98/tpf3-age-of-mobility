# 各国語の訳の用語集（terms_i18n）

Age of Mobility Rework（AoM）を 11 言語（de es fr it nl pl pt_BR ru ko zh_CN zh_TW）に訳すときの表。**1 つの語には、この表の訳を 1 つだけ使う。** 訳を直すときは、ここから直す。ファイルの書き方と点検は [translating.md](translating.md)。

- 訳は機械（AI）の訳で、その言語を話す人の確認は受けていない。
- 根拠は 2 種類に分ける。**バニラの訳に合わせた語**（§1、車両の名前は §6）は、ゲーム（TF3）の `base/strings/<言語>/LC_MESSAGES/base.mo`（PO-Revision-Date は 2026-12-11、de だけ 2026-12-14）から写し、msgid を書いた。**AoM で決めた語**（§2、§4 の一部）は、バニラに項目が無いので、ここで決めた。
- 表の語は、画面に出る形（見出し・ボタン）。文の中では、その言語の文法に合わせて、頭の大文字・小文字、数、格、性を変えてよい。語そのものは変えない。pt_BR のバニラは見出しの語頭をすべて大文字にするが、文の中では小文字にする。
- 先例: Easy Zoning（`hummer_easy_zoning_1/docs/terms_i18n.md`）と BHP の `docs/terms_i18n.md`。重なる語は同じ訳（town、building、Add、Remove、Cancel、tram など）。停留所の zh_TW だけは、BHP の 站牌 でなく 停靠站。

## 0. まちがえやすい所（先に読む）

- **トラムとライトレール**: zh_TW のバニラは、どちらも「輕軌」。特急料金の説明は「鉄道だけ、ライトレールを除く」「トラムも」と分けて書くので、トラム = 輕軌、ライトレール = 輕軌鐵路。zh_TW の ライトレール は、文の初めて出る所に「（在鐵路軌道上行駛）」を**必ず**添える。fr の Métro léger は地下鉄（métro）でない。
- **zh_CN の「客车」**: バスにも鉄道の客車にも読める。バスは 公交车、客車は 客运车厢。車両の名前の中の 客车・巴士 はゲームのまま。
- **英仏海峡トンネルと会社の Eurotunnel**: トンネルは §4 の語、会社の名前はどの言語でもラテン文字の Eurotunnel。
- **billion と trillion**: 言語によって 1000 倍ずれる。§2 の「数と量の語」を見る。
- **バニラの同じつづりの別の語**: Mode・Share・None は、バニラの同じ msgid が別の意味。§2 の「そのほかの語」を使う。
- **運行費と整備費と維持費**: es のバニラは運行費が「Gastos de mantenimiento」。整備費は「revisión」、維持費は「conservación」と書き分ける。fr・it・nl・pt_BR は、維持費（upkeep）と車両の整備（vehicle maintenance）が同じ語（entretien、manutenzione、onderhoud、manutenção）なので、「running and maintenance costs」などの整備には**必ず「車両の」を付ける**（l’entretien des véhicules など）。
- **ボーナスの語**: バニラでは、de の「Bonus」だけの形はパーク、pl の「Premia」と ru の「Бонус」はブースター。ふつうのボーナスは de Prämie（複合語は …bonus でよい。労働者のボーナスは Arbeiterbonus）、pl bonus、ru премия。zh_CN は 加成、1 回きりの褒美だけ 奖励。
- **割増と上乗せ**: 運賃が増える割増（surcharge）と、費用が増える経年劣化の上乗せ（ageing surcharge）は、英語が同じでも別の語（§2）。
- **速さは 3 つある**: 期待速度（expected speed）、旅客の家から目的地までの速さ（trip speed）、特急料金の路線の速さ（average running speed、走行時の平均速度）。混ぜない。特急料金の速さに「表定速度」「停車込み」に当たる語は使わない。
- **町の「評価」と路線の「認定」**: 英語はどちらも rating。別の語（§1 rating、§2 rating of a line）。
- **ブースターと増産**: バニラの Booster と、AoM の output boost は別の語。
- **貨物全体（cargo）と商品貨物（goods cargo）**: 別の語（§1 の「貨物」）。
- **depot と warehouse**: zh_TW は車庫 = 倉庫、倉庫 = 貨物倉庫。zh_CN は 载具仓库 と 仓库。
- **閉じると閉鎖する**: 英語はどちらも Close。産業の「Close for {1}」は閉鎖。

## 1. バニラの訳に合わせた語

msgid の「⟂」は文脈（msgctxt）との区切り。「␠」は msgid の終わりの空白。**太字**は、バニラの項目をそのまま使わず、変えて使う語（訳すときは太字のほうを使う）。理由は表の下の「変えた語」（根拠の msgid の訳から、数や格だけ変えたものがある）。en の欄の「 / 」は、同じ訳を使う別の言い方の区切り。

### 画面・ボタン・設定

| en | ja | msgid | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Line Manager | 路線マネージャー | `Line Manager` | Linien-Manager | Gestor de líneas | Gestionnaire de lignes | Gestore linea | Lijnbeheer | Zarządca linii | Administrador da Linha | Управление маршрутами | 노선 관리자 | 线路管理 | 路線調度視窗 |
| Finances（財務の画面） | 財務 | `Finances` | Finanzen | Finanzas | Finances | Finanze | Financiën | Finanse | Finanças | Финансы | 재정 | 资金 | 財務狀況 |
| Perks（建設メニューのタブ） | パーク | `Perks` | Boni | Ventajas | Atouts | Vantaggi | Voordelen | Zalety | Vantagens | Усиления | 특전 | 福利 | 增益效果 |
| Prospecting | 資源調査 | `Prospecting` | Prospektion | Prospección | Prospection | Prospezione | Prospectie | Poszukiwania | Prospecção | Разведка | 조사 | 资源勘探 | 探勘 |
| Gameplay Settings | ゲームプレイ設定 | `Gameplay Settings` | Gameplay-Einstellungen | Ajustes de la partida | Paramètres de jeu | Impostazioni di gioco | Gameplayinstellingen | Ustawienia rozgrywki | Configurações de Jogo | Настройки игрового процесса | 게임플레이 설정 | 游戏设置 | 遊戲設定 |
| Economy（設定の欄・タブ） | 経済 | `Economy` | Wirtschaft | Economía | Économie | Economia | Economie | Gospodarka | Economia | Экономика | 경제 | 经济 | 經濟 |
| Difficulty | 難易度 | `Difficulty` | Schwierigkeitsgrad | Dificultad | Difficulté | Difficoltà | Niveau | Poziom trudności | Dificuldade | Сложность | 난이도 | 难度 | 難度 |
| Inflation（設定） | インフレ | `Inflation` | Inflation | Inflación | Inflation | Inflazione | Inflatie | Inflacja | Inflação | Инфляция | 인플레이션 | 通货膨胀 | 通貨膨脹 |
| Inflation: None | なし | `inflationFactor⟂None` | Aus | Ninguna | Aucune | Nessuna | Geen | Brak | Nenhuma | Нет | 없음 | 无 | 無 |
| Inflation: Low | 低い | `inflationFactor⟂Low` | Niedrig | Baja | Faible | Ridotta | Laag | Niska | Baixa | Низкая | 낮음 | 低 | 低 |
| Inflation: Normal | 普通 | `inflationFactor⟂Normal` | Normal | Normal | Normale | Normale | Gemiddeld | Normalna | Normal | Нормальная | 보통 | 正常 | 普通 |
| Inflation: High | 高い | `inflationFactor⟂High` | Hoch | Alta | Élevée | Elevata | Hoog | Wysoka | Alta | Высокая | 높음 | 高 | 高 |
| Inflation: Very High | とても高い | `inflationFactor⟂Very High` | Sehr hoch | Muy alta | Très élevée | Molto elevata | Zeer hoog | Bardzo wysoka | Muito Alta | Очень высокая | 매우 높음 | 非常高 | 極高 |
| Settings | 設定 | `Settings` | Einstellungen | Ajustes | Paramètres | Impostazioni | Instellingen | Ustawienia | Configurações | Настройки | 설정 | 设置 | 設定 |
| On | オン | `On` | Ein | Sí | Activé | Sì | Aan | Wł. | Ligado | Вкл. | 켜기 | 打开 | 開啟 |
| Off | オフ | `Off` | Aus | No | Désactivé | **No** | Uit | Wył. | Desligado | Выкл. | 끄기 | 关闭 | 關閉 |
| Close（ウィンドウを閉じる） | 閉じる | `Close` | Schliessen | Cerrar | Fermer | Chiudi | Sluiten | Zamknij | Fechar | Закрыть | 닫기 | 关闭 | 關閉 |
| Cancel | キャンセル・やめる | `Cancel` | Abbrechen | Cancelar | Annuler | Annulla | Annuleren | Anuluj | Cancelar | Отмена | 취소 | 取消 | 取消 |
| Back | 戻る | `Back` | Zurück | Atrás | Retour | Indietro | Terug | Wstecz | Voltar | Назад | 뒤로 | **上一页** | **上一頁** |
| Next | 次へ | `Next` | Weiter | Siguiente | Suivant | Successivo | Volgende | Dalej | Próxima | Далее | 다음 | **下一页** | **下一頁** |
| Show More | さらに表示 | `Show More` | Mehr anzeigen | Mostrar más | Afficher plus | Mostra altro | Meer tonen | Wyświetl więcej | Exibir Mais | Показать больше | 더 보기 | 显示更多 | 顯示更多 |
| Don't show again | 今後は出さない | `Do Not Show Again` | Nicht erneut anzeigen | No volver a mostrar | Ne plus afficher | Non mostrare di nuovo | Niet meer tonen | Nie pokazuj ponownie | Não Exibir Novamente | Не показывать снова | 다시 표시하지 않음 | 不再展示 | 下次不再顯示 |
| All | すべて | `All` | Alle | Todos | Tous | Tutto | Alle | Wszystko | Tudo | Все | 모두 | 所有 | 全部 |
| Statistics | 統計 | `Statistics` | Statistiken | Estadísticas | Statistiques | Statistiche | Statistieken | Statystyki | Estatísticas | Статистика | 통계 | 统计 | 統計數據 |
| Details | 詳細 | `Details` | Details | Detalles | Détails | Dettagli | Details | Szczegóły | Detalhes | Информация | 세부 사항 | 详情 | 詳細資訊 |
| Notifications | 通知 | `Notifications` | Benachrichtigungen | Notificaciones | Notifications | Notifiche | Notificaties | Powiadomienia | Notificações | Уведомления | 알림 | 通知 | 通知 |
| Default Playlist | デフォルトのプレイリスト | `Default Playlist` | Standard-Wiedergabeliste | Lista de reproducción por defecto | Liste de lecture par défaut | Playlist predefinita | Standaardplaylist | Domyślna lista utworów | Lista de Músicas Padrão | Список композиций по умолчанию | 기본 재생 목록 | 默认播放列表 | 預設播放清單 |
| jukebox（曲を選ぶ画面） | ジュークボックス | `Music Player` | Musikplayer | Reproductor de música | Lecteur de musique | Riproduttore musicale | Muziekspeler | Odtwarzacz muzyczny | Tocador de Música | Проигрыватель | 뮤직 플레이어 | 音乐播放器 | 音樂播放器 |
| mods | MOD | `Mods` | Mods | Mods | Mods | Mod | Mods | Mody | Mods | **моды** | 모드 | 模组 | 模組 |
| save（セーブデータ） | セーブ | `mod-tags⟂Savegame` | Spielstand | Partida guardada | Sauvegarde | Salvataggio | Opslaggegevens | Zapis gry | Jogo Salvo | Сохранение | 저장 파일 | **存档** | 遊戲存檔 |
| Climate | 気候 | `Climate` | Klima | Clima | Climat | Clima | Klimaat | Klimat | Clima | Климат | 기후 | 气候 | 氣候 |
| New Game | 新しいゲーム | `New Game` | Neues Spiel | Nueva partida | Nouvelle partie | Nuova partita | Nieuw spel | Nowa gra | Novo Jogo | Новая игра | 새로운 게임 | 新游戏 | 新遊戲 |
| Add | 追加 | `Add` | Hinzufügen | Añadir | Ajouter | Aggiungi | Toevoegen | Dodaj | Adicionar | Добавить | 추가 | 添加 | 加入 |
| Remove | 撤去・削除 | `Remove` | Entfernen | Eliminar | Supprimer | Rimuovi | Verwijderen | Usuń | Remover | Удалить | 제거 | 移除 | 移除 |
| Level | レベル | `Level` | Level | Nivel | Niveau | Livello | Niveau | Poziom | Nível | Уровень | 레벨 | 等级 | 等級 |
| Not Enough Money | 所持金が足りない | `Not Enough Money` | Nicht genug Geld | Dinero insuficiente | Pas assez d’argent | Denaro insufficiente | Onvoldoende geld | Za mało pieniędzy | Sem dinheiro suficiente | Недостаточно средств | 자금 부족 | 资金不足 | 金錢不足 |

- jukebox: バニラの画面の名前は Music Player。AoM の英語の「jukebox」はこれを指すので、この訳を使う
- Statistics: de の AoM のタブだけ、幅のため「Statistik」。バニラの画面を指すときは表のとおり
- 1900 money（§2）: de の設定の名前だけ、幅のため「Preise 1900」「Preise von 1900」と短くする。「1900」だけにはしない（年を選ぶ設定に読める）

変えた語（言語・元の訳 → 使う訳・理由）:

- Off・it: Mai → No。「Mai」は「一度も〜ない」の意味で、機能のオン／オフに合わない。バニラも画質の設定では No（根拠の msgid: `graphics-quality-settings⟂Off`）
- Next・zh_CN: 下一个 → 下一页、zh_TW: 下一個 → 下一頁。AoM では「はじめに」のページ送りのボタン。「下一个」は「次の 1 つ」で、ページに合わない（AoM で決めた）
- Back・zh_CN: 后退 → 上一页、zh_TW: 返回 → 上一頁。上の Next と対。「后退」は後ろへ下がる動き、「返回」は元の画面へ戻る意味に読める（AoM で決めた）
- mods・ru: Модификации → моды。「Модификации」は長い。1 個は мод。バニラの文でも мод が使われる（AoM で決めた）

### 町・住民・評価

| en | ja | msgid | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| town | 町 | `Town` | Stadt | Localidad | Ville | Cittadina | Stad | Miasto | Município | Город | 마을 | 城镇 | 城鎮 |
| towns | 町（複数） | `Towns` | Städte | Localidades | Villes | Cittadine | Steden | Miasta | Municípios | Города | 마을 | 城镇 | 城鎮 |
| residents | 住民 | `Residents` | Einwohner | Residentes | Résidents | Residenti | Inwoners | Mieszkańcy | Habitantes | Жители | 주민 | 居民 | 居民 |
| passengers | 旅客・乗客 | `Passengers` | Passagiere | Pasajeros | Passagers | Passeggeri | Reizigers | **pasażerowie** | Passageiros | Пассажиры | 승객 | 乘客 | 乘客 |
| Town Authority | 町の権限 | `Town Authority` | Stadtverwaltung | Autoridad municipal | Autorité municipale | Autorità cittadina | Plaatselijke autoriteit | Władze miejskie | Autoridade do Município | Городские власти | 마을 권한 | 城镇当局 | 城鎮管理機關 |
| Town Ratings | 町の評価 | `Town Ratings` | Stadtbewertungen | Calificaciones de localidad | Évaluations des villes | Valutazioni cittadina | Stadsbeoordeling | Oceny miast | Classificações do Município | Оценки городков | 마을 평가 | 城镇评级 | 城鎮評價 |
| rating | 評価 | `Rating` | Bewertung | Calificación | Évaluation | Valutazione | Beoordeling | Ocena | Classificação | Рейтинг | 평가 | 评分 | 評價 |
| Pollution Rating | 公害の評価 | `Pollution Rating` | Verschmutzungsbewertung | Calificación de polución | Évaluation de la pollution | Valutazione inquinamento | Beoordeling vervuiling | Ocena zanieczyszczenia | Classificação de Poluição | Оценка загрязнения | 공해 평가 | 污染评分 | 汙染評價 |
| Noise Rating | 騒音の評価 | `Noise Rating` | Lärmbewertung | Calificación de ruido | Évaluation du bruit | Valutazione rumore | Beoordeling geluidsoverlast | Ocena hałasu | Classificação de Barulho | Оценка шума | 소음 평가 | 噪音评分 | 噪音評價 |
| Passenger Happiness Rating | 住民の満足の評価 | `Passenger Happiness Rating` | Bewertung der Passagierzufriedenheit | Calificación de felicidad de los pasajeros | Évaluation du bonheur des passagers | Valutazione felicità passeggeri | Beoordeling reizigersblijdschap | Ocena zadowolenia pasażerów | Classificação da Felicidade dos Passageiros | Уровень удовлетворенности пассажиров | 승객 행복감 평가 | 乘客幸福度评分 | 乘客滿意度評價 |
| Traffic Rating | 交通の評価 | `Traffic Rating` | Verkehrsbewertung | Calificación de tráfico | Évaluation du trafic | Valutazione traffico | Beoordeling verkeer | Ocena ruchu ulicznego | Classificação do Tráfego | Оценка транспорта | 교통 평가 | 交通状况评分 | 交通評價 |
| delivery rating | 「配達」の評価 | `On Time Delivery Rating` | Bewertung der Pünktlichkeit | Valoración de las entregas a tiempo | Évaluation des livraisons à l’heure | Valutazione delle consegne puntuali | Beoordeling van tijdige levering | Ocena terminowości dostaw | Avaliação das entregas no prazo | Оценка своевременности доставки | 정시 배송 평가 | 准时交付评分 | 準時交付評價 |
| Cargo Supply Rating | 供給の評価 | `Cargo Supply Rating` | Bewertung der Güterversorgung | Calificación de suministro de cargamento | Évaluation de l’apport en fret | Valutazione fornitura merci | Beoordeling vrachtaanvoer | Ocena zaopatrzenia w towary | Classificação do Fornecimento de Carga | Оценка грузовых поставок | 화물 공급 평가 | 货物供应评分 | 貨物供應評價 |
| very poor（評価の段） | とても悪い | `town-rating-level⟂Very Poor` | Sehr schlecht | Muy baja | Très insuffisant | Pessima | Zeer slecht | Bardzo złe | Muito Ruim | Очень плохое | 매우 형편없음 | 非常差 | 極差 |
| Pollution Sensitivity | 公害の感度 | `Pollution Sensitivity` | Verschmutzungsempfindlichkeit | Susceptibilidad a la polución | Sensibilité à la pollution | Sensibilità inquinamento | Gevoeligheid vervuiling | Wrażliwość na zanieczyszczenie | Sensibilidade de Poluição | Чувствительность к загрязнению | 공해 민감도 | 污染敏感度 | 汙染靈敏度 |
| Ratings Sensitivity | 評価感度 | `Ratings Sensitivity` | Bewertungsempfindlichkeit | Calificaciones de sensibilidad | Sensibilité des évaluations | Sensibilità valutazioni | Gevoeligheid beoordelingen | Czułość ocen | Sensibilidade de Índices | Чувствительность рейтингов | 평가 민감도 | 评分敏感度 | 評價敏感度 |
| traffic congestion | 渋滞 | `Traffic Congestion` | Stau | Atascos | Embouteillages | Congestione traffico | Filevorming | Zagęszczenie ruchu ulicznego | Congestionamento | Транспортные заторы | 교통 혼잡 | 交通拥堵 | 交通壅塞程度 |
| demand | 需要 | `Demand` | Nachfrage | Demanda | Demande | Domanda | Vraag | Popyt | Demanda | Запрос | 수요 | 需求 | 需求 |
| supply | 供給 | `Supply` | Versorgung | Oferta | Apport | Fornitura | Aanbod | Zaopatrzenie | Oferta | Поставки | 공급 | 供应 | 供給 |
| private transport | 個人輸送機関 | `Private Transport` | Privatverkehr | Transporte privado | Transports privés | Trasporto privato | Privévervoer | Transport prywatny | Transporte Particular | Частный транспорт | 개인교통 | 私人交通 | 私人交通 |
| public transport | 公共交通 | `Public Transport` | Öffentlicher Verkehr | Transporte público | Transports publics | Trasporto pubblico | Openbaar vervoer | Transport publiczny | Transporte Público | Общественный транспорт | 대중교통 | 公共交通 | 大眾交通 |

- town: City・都市と訳さない。es・it・pt_BR・ko は「都市」でない語
- Pollution Sensitivity: バニラの ja は「汚染感度」。AoM の ja は「公害の感度」

変えた語（言語・元の訳 → 使う訳・理由）:

- passengers・pl: Pasażerski → pasażerowie。「Pasażerski」は形容詞（根拠の msgid: `Passengers and All Cargo Types`）

### 産業

| en | ja | msgid | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| industry | 産業 | `Industry` | Industrie | Industria | Industrie | Industria | **industriebedrijf** | Zakład przemysłowy | Indústria | Предприятие | 산업 | 工业 | 產業 |
| industries | 産業（複数） | `Industries` | Industrien | Industrias | Industries | Industrie | Industriebedrijven | Zakłady przemysłowe | Indústrias | Предприятия | 산업 | 工业 | 產業 |
| production | 生産 | `Production` | Produktion | Producción | Production | Produzione | Productie | Produkcja | Produção | Производство | 생산량 | 生产 | 生產 |
| Booster | ブースター | `Booster` | Booster | Refuerzo | Booster | Booster | Booster | Premia | Reforço | Бонус | 부스터 | 促进因素 | 加速效果 |
| Production Speed Boost | 生産速度増加 | `Production Speed Boost` | Produktionsgeschwindigkeits-Boost | Aumento de velocidad de producción | Accélération de la vitesse de production | Incremento velocità di produzione | Productiesnelheidsboost | Premia do szybkości produkcji | Impulso de Velocidade de Produção | Бонус к скорости производства | 생산 속도 부스트 | 生产速度加成 | 生產速度提升 |
| Annual Maximum Consumption | 年間最大消費量 | `Annual Maximum Consumption` | Jährlicher Maximalverbrauch | Consumo máximo anual | Consommation maximale annuelle | Consumo massimo annuale | Jaarlijks maximaal verbruik | Roczne maksymalne zużycie | Consumo Anual Máximo | Годовое максимальное потребление | 연간 최대 소비량 | 年度最大消耗量 | 年度消耗量上限 |
| workers | 労働者 | `Workers` | Arbeiter | Trabajadores | Travailleurs | Lavoratori | Arbeiders | Robotnicy | Trabalhadores | Работники | 근로자 | 工人 | 工人 |
| stocks | 在庫 | `Stocks` | Bestände | Existencias | Stocks | Scorte | Voorraad | Zapasy | Estoques | Запасы | 재고 | 库存 | 庫存 |
| consumed | 消費した | `Consumed` | Verbraucht | Consumido | Consommé | Consumato | Verbruikt | Zużyte | Consumido | Потреблено | 소비됨 | 已消耗 | 已消耗 |
| capacity（容量・定員） | 容量 | `Capacity` | Kapazität | Capacidad | Capacité | Capacità | Capaciteit | Pojemność | Capacidade | **вместимость** | 수용력 | 容量 | 容量 |
| Greenify | 緑化 | `Greenify` | **Begrünung** | Ecologizar | Verdir | Ecologizza | Vergroenen | Ekologizacja | Deixar Sustentável | Повысить экологичность | 녹화 | 环保化 | 綠化 |
| Industry Greenification（会社の報酬） | 産業の緑化 | `Industry Greenification` | Industriebegrünung | Ecologización industrial | Verdissement de l’industrie | Inverdimento dell’industria | Vergroenen van de industrie | Zazielenianie przemysłu | Ecologização industrial | Озеленение предприятия | 산업 녹화 | 工业绿色化 | 產業綠化 |
| Cleaning Plant | 清掃工場 | `Cleaning Plant` | Reinigungsanlage | Planta de limpieza | Station de dépollution | Impianto di bonifica | Zuiveringsinstallatie | Oczyszczalnia | Estação de Limpeza | Очистная установка | 정화 시설 | 净化厂 | 淨化廠 |
| Industry Closing | 産業の閉鎖 | `Industry Closing` | Industrieschliessung | Cierre de industria | Fermeture de l’industrie | Chiusura dell’industria | Sluiting van industrie | Zamknięcie przemysłu | Fechamento da indústria | Предприятие закрывается | 산업 폐쇄 | 工业关闭 | 工業關閉 |
| Industry Closing Frequency | 産業閉鎖頻度 | `Industry Closing Frequency` | Häufigkeit von Industrieschliessungen | Frecuencia de cierre de industrias | Fréquence de fermeture des industries | Frequenza di chiusura delle industrie | Frequentie van industriesluitingen | Częstotliwość zamykania przemysłu | Frequência de fechamento de indústrias | Частота закрытия промышленных предприятий | 산업 폐쇄 빈도 | 工业关闭频率 | 工業關閉頻率 |
| Company Rank | 会社のランク | `Company Rank` | Unternehmensrang | Rango de la empresa | Rang d’entreprise | Grado azienda | Bedrijfsrang | Ranga firmy | Ranque da Empresa | Ранг компании | 회사 랭크 | 公司等级 | 公司等級 |
| rank {n} | ランク {n} | `Rank {rank}` | Karrierestufe {rank} | Rango {rank} | Rang {rank} | Grado {rank} | Rang {rank} | Ranga – {rank} | Ranque {rank} | Ранг {rank} | 랭크 {rank} | 级别{rank} | 等級{rank} |
| Warehouse | 倉庫 | `Warehouse` | Lager | Almacén | Entrepôt | Magazzino | Opslagplaats | Magazyn | Armazém | Склад | 창고 | 仓库 | 貨物倉庫 |
| landmark | ランドマーク | `Landmark` | Wahrzeichen | Monumento | Lieu emblématique | Luogo di riferimento | Trekpleister | Budynek specjalny | Marco | Достопримечательность | 랜드마크 | 地标 | 地標 |

- industry: 数えられる 1 か所の施設を指す。pl・ru は zakład przemysłowy・предприятие
- consumed: 動詞の consume（消費する）も、この語の動詞の形にする（de verbrauchen、es consumir、fr consommer、it consumare、nl verbruiken、pl zużywać、pt_BR consumir、ru потреблять、ko 소비하다、zh 消耗）
- Industry Greenification: AoM の英語の「industry greenify」はこれを指す

変えた語（言語・元の訳 → 使う訳・理由）:

- Greenify・de: Begrünen → Begrünung。見出しにも文の中にも名詞で出る（会社の報酬 Industriebegrünung と同じ形。AoM で決めた）
- industry・nl: Industrie → industriebedrijf。1 か所の産業を指すとき。「Industrie」は業種全体（根拠の msgid: `Industry Founded`）
- capacity・ru: Вмест. → вместимость。「Вмест.」は略した形（根拠の msgid: `Total Capacity`）

### 公害と騒音

| en | ja | msgid | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| pollution | 公害 | `Pollution` | Verschmutzung | Polución | Pollution | Inquinamento | Vervuiling | Zanieczyszczenie | Poluição | Загрязнение | 공해 | 污染 | 汙染 |
| noise | 騒音 | `Noise` | Lärm | Ruido | Bruit | Rumore | Geluidsoverlast | Hałas | Barulho | Шум | 소음 | 噪音 | 噪音 |
| Vehicle Pollution | 車両の公害 | `Vehicle Pollution` | Fahrzeug-Verschmutzung | Polución del vehículo | Pollution des véhicules | Inquinamento veicoli | Vervuiling voertuig | Zanieczyszczenie od pojazdów | Poluição do Veículo | Уровень выбросов транспорта | 운송 수단 공해 | 载具污染 | 車輛汙染 |
| Vehicle Noise | 車両の騒音 | `Vehicle Noise` | Fahrzeug-Lärm | Ruido del vehículo | Bruit des véhicules | Rumore veicoli | Geluidsoverlast voertuig | Hałas pojazdów | Barulho do Veículo | Уровень шума транспорта | 운송 수단 소음 | 载具噪音 | 車輛噪音 |

### お金

| en | ja | msgid | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| income | 収入 | `Income` | Einnahmen | Ingresos | Revenus | Entrate | Inkomsten | Przychód | Renda | Доходы | 수입 | 收入 | 收入 |
| Passenger Income | 運賃収入（旅客） | `Passenger Income` | Passagiereinnahmen | Ingresos por los pasajeros | Revenu passagers | Entrate passeggeri | Inkomsten reizigers | Przychód z pasażerów | Renda por Passageiros | Доход от пассажиров | 승객 수입 | 乘客收入 | 客運收益 |
| Cargo Income | 貨物の収入 | `Cargo Income` | Gütereinnahmen | Ingresos por el cargamento | Revenu fret | Entrate carichi | Inkomsten vracht | Przychód z towarów | Renda por Carga | Доход от грузов | 화물 수입 | 货物收入 | 貨運收益 |
| expenses | 費用（合計の欄） | `Expenses` | Ausgaben | Gastos | Dépenses | Spese | Uitgaven | Rozchód | Despesas | Расходы | 비용 | 支出 | 支出 |
| cost | 費用・コスト | `Cost` | Kosten | Coste | Coût | Costo | Kosten | Koszt | Custo | Стоимость | 비용 | 成本 | 成本 |
| Balance | 収支 | `Balance` | Ertrag | Saldo | Solde | Saldo | Saldo | Bilans | Saldo | Баланс | 잔액 | 盈亏 | 收支 |
| Running Costs | 運行費・ランニングコスト | `Running Costs` | Betriebskosten | Gastos de mantenimiento | Coûts d’exploitation | Costi operativi | Gebruikskosten | Koszty bieżące | Custos Operacionais | Экспл. расходы | 운영 비용 | 运营成本 | 運行成本 |
| Upkeep | 維持費 | `Upkeep` | Unterhalt | Conservación | Entretien | Manutenzione | Onderhoud | Utrzymanie | Manutenção | Обслуживание | **유지비** | **维护成本** | **維護費** |
| Vehicle Maintenance | 車両の整備 | `Vehicle Maintenance` | Fahrzeugwartung | **revisión de vehículos** | Entretien des véhicules | Manutenzione veicolo | Voertuigonderhoud | Konserwacja pojazdów | Manutenção de Veículos | Техобслуживание транспорта | 운송 수단 유지보수 | 载具维护 | 車輛維修 |
| Infrastructure Upkeep | インフラの維持費 | `Infrastructure Upkeep` | Unterhalt der Infrastruktur | Conservación de infraestructura | Entretien des infrastructures | Manutenzione infrastrutture | Onderhoud infrastructuur | Utrzymanie infrastruktury | Manutenção de Infraestrutura | Обслуживание инфраструктуры | 기반 시설 관리 | 基础设施建筑维护成本 | 基礎設施維護 |
| Upkeep Tracks | 線路の維持費 | `Upkeep Tracks` | Unterhalt Gleise | Conservación de vías | Coût d’entretien des voies | Manutenzione binari | Onderhoud spoor | Utrzymanie torów | Manutenção de Trilhos | Содержание путей | **선로 유지비** | 轨道维护成本 | **軌道維護費** |
| Upkeep Roads | 道路の維持費 | `Upkeep Roads` | Unterhalt Strassen | Conservación de carreteras | Coût d’entretien des routes | Manutenzione strade | Onderhoud wegen | Utrzymanie dróg | Manutenção de Vias | Содержание дорог | **도로 유지비** | 道路维护成本 | **道路維護費** |
| Upkeep Stations | 駅の維持費 | `Upkeep Stations` | Unterhalt Stationen | Conservación de estaciones | Coût d’entretien des gares | Manutenzione stazioni | Onderhoud stations | Utrzymanie dworców | Manutenção de Estações | Содержание остановок | **정류장 유지비** | 车站维护成本 | **車站維護費** |
| loan | 融資 | `Loans` | Darlehen | Préstamos | Emprunts | Prestiti | Leningen | Kredyty | Empréstimos | Займы | 대출 | 贷款 | 貸款 |
| Loan Interest | 融資利息 | `Loan Interest` | Darlehenszinsen | Interés del préstamo | Intérêts sur les emprunts | Interessi prestito | Rente | Odsetki od kredytu | **juros do empréstimo** | Проценты по займам | 대출 이자 | 贷款利息 | 貸款利息 |
| Loan Amount | 融資総額 | `Loan Amount` | Darlehensbetrag | Cantidad del préstamo | Montant de l’emprunt | Entità prestito | Geleend bedrag | Wysokość kredytu | Valor do Empréstimo | Сумма займа | 대출 금액 | 贷款总额 | 貸款金額 |
| Offers（銀行のオファー） | オファー | `Offers` | Angebote | Ofertas | Offres | Offerte | Aanbiedingen | Oferty | Ofertas | Предложения | 제의 | **贷款方案** | 提案 |
| Subsidies | 助成金 | `Subsidies` | Subventionen | Subvenciones | Contrats | Commesse | Subsidies | Subsydia | Subsídios | Субсидии | 보조금 | 补贴 | 補助 |
| {money} a year | {money}／年 | `{money} per Year` | {money} pro Jahr | {money} por año | {money} par an | {money} all'anno | {money} per jaar | {money} rocznie | {money} por ano | {money} в год | 연 {money} | {money} / 年 | 每年{money}元 |

変えた語（言語・元の訳 → 使う訳・理由）:

- Upkeep・ko: 관리 → 유지비。「관리」は「管理」とも読める（根拠の msgid: `Upkeep Buildings`）
- save・zh_CN: 保存游戏 → 存档。「保存游戏」は「保存する」と読め、記録する先の名詞にならない。バニラも本文では 存档 が多い
- Offers・zh_CN: 出价 → 贷款方案。「出价」は入札の値に読める。バニラも融資の説明の本文では 贷款方案
- Upkeep・zh_CN: 建筑维护成本 → 维护成本。「建筑维护成本」は建物だけの意味（根拠の msgid: `Upkeep Tracks`）
- Upkeep・zh_TW: 維護 → 維護費。「維護」だけでは費用と分からない（根拠の msgid: `Upkeep Buildings`）
- Vehicle Maintenance・es: Mantenimiento de vehículos → revisión de vehículos。es の運行費が「Gastos de mantenimiento」なので、整備を mantenimiento と書くと運行費と区別できない（AoM で決めた）
- Upkeep Tracks・ko: 관리 선로 → 선로 유지비。上の Upkeep に合わせた（AoM で決めた）
- Upkeep Tracks・zh_TW: 維護軌道 → 軌道維護費。上の Upkeep に合わせた（AoM で決めた）
- Upkeep Roads・ko: 관리 도로 → 도로 유지비。上の Upkeep に合わせた（AoM で決めた）
- Upkeep Roads・zh_TW: 維護道路 → 道路維護費。上の Upkeep に合わせた（AoM で決めた）
- Upkeep Stations・ko: 관리 정류장 → 정류장 유지비。上の Upkeep に合わせた（AoM で決めた）
- Upkeep Stations・zh_TW: 維護車站 → 車站維護費。上の Upkeep に合わせた（AoM で決めた）
- Loan Interest・pt_BR: Interesse em Empréstimo → juros do empréstimo。「Interesse」は「関心」の意味。バニラの年利率は Taxa de Juros Anual（根拠の msgid: `Annual Interest Rate`）

### 車両

| en | ja | msgid | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| vehicle | 車両 | `Vehicle` | Fahrzeug | Vehículo | Véhicule | Veicolo | Voertuig | Pojazd | Veículo | **транспорт（1 台は транспортное средство）** | 운송 수단 | 载具 | 車輛 |
| vehicles | 車両（複数） | `Vehicles` | Fahrzeuge | Vehículos | Véhicules | Veicoli | Voertuigen | Pojazdy | Veículos | Транспорт | 운송 수단 | 载具 | 車輛 |
| road vehicles | 道路の車両 | `Road Vehicles` | Strassenfahrzeuge | Vehículos de carretera | Véhicules routiers | Veicoli stradali | Wegvoertuigen | Pojazdy drogowe | Veículos Viários | Дорожный транспорт | 도로 운송 수단 | 道路载具 | 道路車輛 |
| bus | バス | `mod-tags⟂Bus` | Bus | Autobús | Bus | Autobus | Bus | Autobus | Ônibus | Автобус | 버스 | 公交车 | 公車 |
| buses | バス（複数） | `Buses` | Busse | Autobuses | Bus | Autobus | Bussen | Autobusy | Ônibus | Автобусы | 버스 | **公交车** | 公車 |
| truck | トラック | `mod-tags⟂Truck` | Lkw | Camión | Camion | Camion | Vrachtwagen | Ciężarówka | Caminhão | **грузовик** | 트럭 | 卡车 | 卡車 |
| trucks | トラック（複数） | `Trucks` | Lkws | Camiones | Camions | Camion | Vrachtwagens | Ciężarówki | Caminhões | Грузовики | 트럭 | 卡车 | 卡車 |
| tram | トラム | `Tram` | Tram | Tranvía | Tramway | Tram | Tram | Tramwaj | Bonde | Трамвай | 전차 | 有轨电车 | 輕軌 |
| trams | トラム（複数） | `Trams` | Trams | Tranvías | Tramways | Tram | Trams | Tramwaje | Bondes | Трамваи | 전차 | 有轨电车 | 輕軌 |
| train | 列車 | `Train` | Zug | Tren | Train | Treno | Trein | Pociąg | Trem | Поезд | 열차 | 列车 | 火車 |
| trains | 列車（複数） | `Trains` | Züge | Trenes | Trains | Treni | Treinen | Pociągi | Trens | Поезда | 열차 | 列车 | 列車 |
| ship | 船 | `Ship` | Schiff | Barco | Navire | Nave | Schip | Statek | Navio | Судно | 선박 | 船舶 | 船舶 |
| ships | 船（複数） | `Ships` | Schiffe | Barcos | Navires | Navi | Schepen | Statki | Navios | Суда | 선박 | **船舶** | 船舶 |
| plane | 飛行機 | `mod-tags⟂Plane` | Flugzeug | Avión | Avion | Aeroplano | Vliegtuig | Samolot | Avião | Самолет | 비행기 | 飞机 | 飛機 |
| planes | 飛行機（複数） | `Planes` | **Flugzeuge** | Aviones | Avions | Aeroplani | Vliegtuigen | Samoloty | Aviões | Самолеты | 비행기 | 飞机 | 飛機 |
| helicopter | ヘリコプター | `mod-tags⟂Helicopter` | Helikopter | Helicóptero | Hélicoptère | Elicottero | Helikopter | Helikopter | Helicóptero | Вертолет | 헬리콥터 | 直升机 | 直升機 |
| locomotive | 機関車 | `Locomotive` | Lokomotive | Locomotora | Locomotive | Locomotiva | Locomotief | Lokomotywa | Locomotiva | Локомотив | 기관차 | 机车 | 機車頭 |
| wagons（貨車） | 貨車 | `Cargo Wagons` | Güterwagen | Vagones de cargamento | Wagons de fret | Vagone merci | Goederenwagons | Wagony towarowe | Vagões de Carga | Грузовые вагоны | 화물 차량 | 货运车厢 | 貨運車廂 |
| coaches・passenger wagons | 客車 | `Passenger Wagons` | Personenwagen | Vagones de pasajeros | Voitures de voyageurs | Vagoni passeggeri | Personenrijtuig | Wagony pasażerskie | Vagões de Passageiros | Пассажирские вагоны | 승객 차량 | 客运车厢 | 客運車廂 |
| multiple unit | 動力分散方式車両（電車・気動車） | `Multiple Unit` | Triebzug | Unidad múltiple | Automotrice | Unità multipla | Treinstel | **zespół trakcyjny** | Unidade Múltipla | **моторвагонный поезд** | 다중동차 | 动车组 | 聯結式列車 |
| railcar（気動車） | 気動車 | `Railcar` | Triebwagen | Automotor | Autorail | **automotrice** | Motorrijtuig | Wagon silnikowy | **automotriz** | Автомотриса | 동차 | **内燃动车** | **柴油客車** |
| light rail | ライトレール | `Light Rail` | Stadtbahn | Tren ligero | Métro léger | Ferrovia leggera | Lightrail | Lekkie koleje | Veículo Leve Sobre Trilhos | Легкая железная дорога | 경전철 | 轻轨 | **輕軌鐵路** |
| horse（馬車） | 馬 | `Horse` | Pferd | Caballo | Cheval | Cavallo | Paard | Konna | Cavalo | Лошадь | 말 | 马 | 馬匹 |
| electric（駆動方式） | 電気 | `Electric` | Elektrisch | **eléctrico** | Électrique | Elettrico | Elektrisch | **elektryczny** | Elétrico | **электрический** | 전기 | 电动 | 電氣 |
| diesel | ディーゼル | `Diesel` | Diesel | Diésel | Diesel | Diesel | Diesel | **diesel** | Diesel | Дизель | 디젤 | 柴油 | 柴油 |
| steam（駆動方式） | 蒸気 | `Steam` | Dampf | Vapor | Vapeur | Vapore | Stoom | Parowa | Vapor | Пар | 증기 | 蒸汽 | 蒸汽 |
| Electrification | 電化 | `Electrification` | Elektrifizierung | Electrificación | Électrification | Elettrificazione | Elektrificatie | Elektryfikacja | Eletrificação | Электрификация | 전철화 | 电气化 | 電氣化 |
| Lifetime Reached（耐用年数を過ぎた） | 耐用期限に到達 | `Lifetime Reached` | Lebensdauer erreicht | Vida útil cumplida | Durée de vie atteinte | Durata massima raggiunta | Max. levensduur bereikt | Osiągnięto koniec okresu trwałości | Vida útil alcançada | Срок службы истек | 수명 도달함 | 已达到使用寿命。 | 已達使用年限 |
| Age（使用年数） | 年数 | `Age` | Alter | Edad | Âge | Età | Leeftijd | Wiek | Idade | Возраст | 연식 | 车龄 | 年份 |
| Top Speed | 最高速度 | `Top Speed` | Höchstgeschwindigkeit / Höchsttempo | Velocidad máxima | Vitesse maximale | Velocità massima | Topsnelheid | Największa prędkość | Velocidade Máxima | Максимальная скорость | 최고 속도 | 最大速度 | 最高速度 |
| Loading Speed | 積込速度 | `Loading Speed` | Ladegeschwindigkeit | Velocidad de carga | Vitesse de chargement | Velocità di caricamento | Laadsnelheid | Szybkość załadunku | Velocidade de Carregamento | Скорость обработки грузов | 상차 속도 | 装载速度 | 裝載速度 |
| Frequency（運行間隔） | 運行間隔・頻度 | `Frequency` | Takt | Frecuencia | Fréquence | Frequenza | Frequentie | Częstotliwość | Frequência | Частота | 빈도 | 发车间隔 | 頻率 |
| Replace | 買い替える・入れ替える | `Replace` | Ersetzen | Sustituir | Remplacer | Sostituisci | Vervangen | Zastąp | Substituir | Заменить | 교체 | 替换 | 替換 |
| Buy Vehicles | 車両を買う | `Buy Vehicles` | Fahrzeuge kaufen | Comprar vehículos | Acheter des véhicules | Acquista veicoli | Voertuigen kopen | Kup pojazdy | Comprar Veículos | Купить транспорт | 운송 수단 구매 | 购买载具 | 購買車輛 |

- tram・trams: de の性は女性（die Tram、erste Dieseltram）。バニラの de は die と das が混ざる
- Top Speed: de の Höchsttempo は、幅の狭い表の見出しだけ。文の中は Höchstgeschwindigkeit
- wagons: it は複数なら vagoni merci
- railcar: **event_container の「from truck or railcar into a warehouse」だけは貨車**（ja も「トラックや貨車から」）。そこでは「貨車」の行の訳を使う
- light rail: pt_BR は長いので、2 回目からと短い欄は VLT

変えた語（言語・元の訳 → 使う訳・理由）:

- vehicle・ru: Транспортное средство → транспорт（1 台は транспортное средство）。長いので、数えないところはバニラの別の項目の形（根拠の msgid: `mod-tags⟂Vehicle`）
- buses・zh_CN: 客车 → 公交车。バニラの「客车」は鉄道の客車にも使われ、鉄道とバスが並ぶ文で取り違える。バニラは City Bus や停留所の説明も 公交车（根拠の msgid: `mod-tags⟂Bus`）
- truck・ru: Фургон → грузовик。「Фургон」は箱型の車だけ。Trucks は Грузовики（根拠の msgid: `Trucks`）
- ships・zh_CN: 船只 → 船舶。単数と同じ語にそろえた（根拠の msgid: `Ship`）
- planes・de: Flugzeug → Flugzeuge。バニラは単数形のまま（根拠の msgid: `Large Airplanes and Airport Available`）
- multiple unit・pl: Zespół → zespół trakcyjny。「Zespół」だけでは「チーム」とも読める（AoM で決めた）
- multiple unit・ru: Поезд → моторвагонный поезд。「Поезд」は列車と同じ語で区別できない（AoM で決めた）
- railcar・it: Vagone ferroviario → automotrice。「Vagone ferroviario」は動力の無い車両とも読める（AoM で決めた）
- railcar・pt_BR: Vagão → automotriz。「Vagão」は貨車・客車と同じ語（AoM で決めた）
- railcar・zh_CN: 车厢 → 内燃动车。「车厢」は客車と同じ語（AoM で決めた）
- railcar・zh_TW: 鐵路車輛 → 柴油客車。「鐵路車輛」は鉄道車両全体（AoM で決めた）
- light rail・zh_TW: 輕軌 → 輕軌鐵路。zh_TW はトラムも「輕軌」。この MOD は「トラム」と「ライトレール」を分けて書くので、分けないと意味が逆になる（AoM で決めた）
- electric・es: Con electricidad → eléctrico。「Con electricidad」は一覧の語にならない（根拠の msgid: `Electric Trains Available`）
- electric・pl: Elektryczna → elektryczny。名詞に合わせて変える。バニラは女性形（根拠の msgid: `Electric Trams Available`）
- electric・ru: Электропути → электрический。「Электропути」は電化した線路の意味（AoM で決めた）
- diesel・pl: Spalinowa → diesel。「Spalinowa」は内燃機関（下の combustion）に使う。一覧では combustion と diesel が分かれている（AoM で決めた）

### 路線・駅・設備

| en | ja | msgid | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| line | 路線 | `Line` | Linie | Línea | Ligne | Linea | Lijn | Linia | Linha | Маршрут | 노선 | 线路 | 路線 |
| lines | 路線（複数） | `Lines` | Linien | Líneas | Lignes | Linee | Lijnen | Linie | Linhas | Маршруты | 노선 | 线路 | 路線 |
| station（駅全般） | 駅 | `Station` | Station | Estación | Gare | Stazione | Station | Dworzec | Estação | Остановка | 정류장 | 站 | 站 |
| train station | 鉄道駅 | `Train Station` | Bahnhof | Estación de tren | Gare ferroviaire | Stazione ferroviaria | Treinstation | Dworzec kolejowy | Estação de Trem | Железнодорожная станция | 열차 정류장 | 火车站 | 火車站 |
| terminals | ターミナル | `Terminals` | Terminals | Terminales | Terminaux | Terminal | Terminals | Terminale | Terminais | Терминалы | 터미널 | 站台 | 總站 |
| port | 港 | `Port` | Hafen | Puerto | Port | Porto | Haven | Port | Porto | Порт | 항구 | 港口 | 港口 |
| airport | 空港 | `Airport` | Flughafen | Aeropuerto | Aéroport | Aeroporto | Luchthaven | Lotnisko | Aeroporto | Аэропорт | 공항 | 机场 | 機場 |
| depot | 車庫 | `Depot` | Depot | Depósito | Dépôt | Deposito | Depot | Baza | Pátio | Депо | 차고지 | 载具仓库 | 倉庫 |
| depots | 車庫（複数） | `Depots` | Depots | Depósitos | Dépôts | Depositi | Depots | Bazy | Pátios | Депо | 차고지 | 载具仓库 | 倉庫 |
| ship depot | 船舶格納庫 | `Ship Depot␠` | Schiffsdepot | Depósito de barcos | Dépôt maritime | Deposito navale | Scheepswerf | Hangar okrętowy | Pátio de Navios | Верфь | 선박 차고지 | **船坞** | 船舶倉庫 |
| Maintenance Building | メンテナンス設備 | `Maintenance Building` | Wartungsgebäude | Edificio de mantenimiento | Bâtiment de maintenance | Edificio manutenzione | Onderhoudswerkplaats | Warsztat konserwacyjny | Edifício de Manutenção | Здание техобслуживания | 유지보수용 건물 | 维护设施 | 維修設施 |
| Maintenance Buildings | メンテナンス設備（複数） | `Maintenance Buildings` | Wartungsgebäude | Edificios de mantenimiento | Bâtiments d’entretien | Edifici manutenzione | Onderhoudswerkplaatsen | Warsztaty konserwacyjne | Edifícios de Manutenção | Здания техобслуживания | 유지보수용 건물 | 维护设施 | 維修設施 |
| Oil Platform | 石油プラットフォーム | `Oil Platform` | Ölbohrinsel | Plataforma petrolífera | Plateforme pétrolière | Piattaforma petrolifera | Olieplatform | Platforma wiertnicza | Plataforma Petrolífera | Нефтяная платформа | 석유 굴착 플랫폼 | 石油钻井平台 | 鑽油平台 |
| fishing ground | 漁場 | `Fishing Ground` | Fischzucht | Caladero | Zone de pêche | Area di pesca | Visgrond | Staw rybacki | Área de Pesca | Рыболовное угодье | 낚시터 | 渔场 | 漁場 |
| tracks | 線路 | `Tracks` | Gleise | Vías | Voies | Binari | Sporen | Tory | Trilhos | Пути | 선로 | 轨道 | 軌道 |
| road | 道路 | `Road` | Strasse | Carretera | Route | Strada | Weg | Droga | Via | Дорога | 도로 | 道路 | 道路 |
| roads | 道路（複数） | `Roads` | Strassen | Carreteras | Routes | Strade | Wegen | Drogi | Vias | Дороги | 도로 | 道路 | 道路 |
| motorway・highway（高速道路） | 高速道路 | `Highways` | Autobahnen | Autopistas | Autoroutes | Autostrade | Snelwegen | Autostrady | Rodovias | **автомагистрали** | 고속도로 | 高速公路 | 高速公路 |
| signals | 信号 | `Signals` | Signale | Señales | Signaux | Segnali | Seinen | Sygnalizatory | Sinalizações | Семафоры | 신호기 | 信号 | 號誌 |
| Rail（輸送手段の欄） | 鉄道 | `carrier⟂Rail` | Schiene | Raíl | Rail | Ferrovia | Spoor | Koleje | Ferrovia | Рельсы | 철도 | 铁轨 | 鐵道 |
| Road（輸送手段の欄） | 道路 | `carrier⟂Road` | Strasse | Carretera | Route | Strada | Weg | Droga | Via | Дорога | 도로 | 道路 | 道路 |
| Water（輸送手段の欄） | 船 | `carrier⟂Water` | Wasser | Agua | Eau | Acqua | Water | Woda | Água | Вода | 수상 | 水域 | 水域 |
| Air（輸送手段の欄） | 飛行機 | `carrier⟂Air` | Luft | Aire | Air | Aria | Lucht | Lotnictwo | Ar | Воздух | 항공 | 航空 | 航空 |
| bridge | 橋 | `Bridge` | Brücke | Puente | Pont | Ponte | Brug | Most | Ponte | Мосты | 교량 | 桥梁 | 橋梁 |
| tunnel | トンネル | `Tunnel` | Tunnel | Túnel | Tunnel | Tunnel | Tunnel | Tunel | Túnel | Туннели | 터널 | 隧道 | 隧道 |
| level crossing | 踏切 | `Rail Crossing` | Bahnübergang | Cruce de raíles | Passage à niveau | Incrocio ferroviario | Overweg | Przejazd kolejowy | Cruzamento Ferroviário | Железнодорожный переезд | 철도 건널목 | 铁路道口 | 平交道 |
| building | 建物 | `Building` | Gebäude | Edificio | Bâtiment | Edificio | Gebouw | Budynek | Edifício | Здание | 건물 | 建筑 | 建築 |
| destination | 目的地 | `Destination` | Ziel | Destino | Destination | Destinazione | Bestemming | Punkt docelowy | Destino | Направление | 목적지 | 终点 | 目的地 |
| Destinations | 目的地（複数） | `Destinations` | Ziele | Destinos | Destinations | Destinazioni | Bestemmingen | Punkty docelowe | Destinos | Направления | 목적지 | 目的地 | 目的地 |

- line: 鉄道の「線」（実在の路線の名前）は各国語のふつうの呼び方でよい
- station: 駅・停留所・ターミナルをまとめて言うとき。鉄道の駅は次の行
- depot: zh_TW は車庫 = 倉庫、倉庫 = 貨物倉庫。取り違えない
- Rail: Rail・Road・Water・Air は、統計のタブの輸送手段の欄の短い札。文の中の「鉄道」は §2 の railway
- Road: 「Road & tram」は、この語とトラムの訳を & に当たる語でつなぐ

変えた語（言語・元の訳 → 使う訳・理由）:

- ship depot・zh_CN: 船舶载具仓库 → 船坞。ふつうの語で短い。下の「msgid の一部の語」と同じ（根拠の msgid: `Show Ship Depots`）
- motorway・highway・ru: Шоссе → автомагистрали。「Шоссе」は一般の幹線道路も指す。史実の Autobahn・Interstate・M1 を書くため（AoM で決めた）

### 貨物

| en | ja | msgid | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| cargo | 貨物 | `Cargo` | Güter | Cargamento | Fret | **carico** | Vracht | Towar | Carga | Груз | 화물 | 货物 | 貨物 |
| goods cargo（種別 GOODS） | 商品貨物 | `Goods` | Stückgut | Mercancías | Marchandises | **merci generiche** | Goederen | **produkty** | Mercadorias | Товары | 상품 | 货品 | 一般貨物 |
| bulk cargo（ばら積み貨物） | ばら積み貨物 | `Bulk` | Schüttgut | A granel | Vrac | Merci sfuse | Bulk | **towary sypkie** | A Granel | Сыпучий груз | 벌크 | 散货 | 散裝貨物 |
| universal（汎用） | 汎用 | `Universal` | Universell | Universal | Universel | Universale | Universeel | Uniwersalny | Universal | Универсальная | 범용 | 通用 | 通用 |
| flatbed（長物） | 長物 | `Flatbed` | Sperrgut | De plataforma | Plateau | Merci ingombranti | Dieplader | Platforma | Plataforma | Негабаритный груз | 평상식 | 平板货物 | 平板貨物 |
| bricks | レンガ | `Bricks` | Ziegel | Ladrillos | Briques | Mattoni | Bakstenen | Cegły | Tijolos | Кирпичи | 벽돌 | 砖 | 磚塊 |
| cement | セメント | `Cement` | Zement | Cemento | Ciment | Cemento | Cement | Cement | Cimento | Цемент | 시멘트 | 水泥 | 水泥 |
| planks | 板 | `Planks` | Bretter | Tablones | Planches | Assi | Planken | Deski | Tábuas | Доски | 널빤지 | 木板 | 木板 |
| sand | 砂 | `Sand` | Sand | Arena | Sable | Sabbia | Zand | Piasek | Areia | Песок | 모래 | 沙 | 沙子 |
| chemicals | 化学物質 | `Chemicals` | Chemikalien | Químicos | Produits chimiques | Sostanze chimiche | Chemicaliën | Chemikalia | Produtos Químicos | Химические вещества | 화학 물질 | 化学品 | 化學品 |
| coal | 石炭 | `Coal` | Kohle | Carbón | Charbon | Carbone | Steenkool | Węgiel | Carvão | Уголь | 석탄 | 煤 | 煤 |
| fuel | 燃料 | `Fuel` | Treibstoff | Combustible | Carburant | Carburante | Brandstof | Paliwo | Combustível | Топливо | 연료 | 燃料 | 燃料 |
| tools | 道具 | `Tools` | Werkzeuge | Herramientas | Outils | Strumenti | Gereedschap | Narzędzia | Ferramentas | Инструменты | 도구 | 工具 | 工具 |
| machines | 機械 | `Machines` | Maschinen | Máquinas | Machines | Macchinari | Machines | Maszyny | Máquinas | Оборудование | 기계 | 机械 | 機械 |
| fertilizer | 肥料 | `Fertilizer` | Dünger | Fertilizante | Engrais | Fertilizzanti | Kunstmest | Nawozy | Fertilizante | Удобрения | 비료 | 肥料 | 肥料 |
| meat | 肉 | `Meat` | Fleisch | Carne | Viande | Carne | Vlees | Mięso | Carne | Мясо | 고기 | 肉 | 肉品 |
| fish | 魚 | `Fish` | Fisch | Pescado | Poisson | Pesce | Vis | Ryby | Peixes | Рыба | 어류 | 鱼 | 漁獲 |
| vegetables | 野菜 | `Vegetables` | Gemüse | Vegetales | Légumes | Verdure | Groente | Warzywa | Vegetais | Овощи | 채소 | 蔬菜 | 蔬菜 |
| beverages | 飲料 | `Beverages` | Getränke | Bebidas | Boissons | Bevande | Drank | Napoje | Bebidas | Напитки | 음료 | 饮料 | 飲料 |
| canned food | 缶詰 | `Canned Food` | Konserven | Comida enlatada | Conserves | Cibo in scatola | Conserven | Konserwy | Comida Enlatada | Консервы | 통조림 | 罐装食品 | 罐頭食品 |
| grain | 穀物 | `Grain` | Getreide | Grano | Céréales | Cereali | Graan | Zboża | Grãos | Зерно | 곡물 | 谷物 | 穀物 |
| books | 本 | `Books` | Bücher | Libros | Livres | Libri | Boeken | Książki | Livros | Книги | 도서 | 书籍 | 書籍 |
| clothes | 衣類 | `Clothes` | Kleidung | Ropa | Vêtements | Indumenti | Kleding | Ubrania | Roupas | Одежда | 의류 | 服装 | 衣物 |
| farm（作物の農場） | 農場 | `INDUSTRIES_FARM_NAME` | Bauernhof | Granja de cultivos | Exploitation agricole | Azienda agricola | Landbouwbedrijf | Gospodarstwo rolne | Fazenda Agrícola | Земледельческая ферма | 작물 농장 | 作物农场 | 作物農場 |
| ranch（牧畜農場） | 牧場 | `INDUSTRIES_LIVESTOCK_FARM_NAME` | Viehzuchtbetrieb | Granja de ganado | Ferme d’élevage | Allevamento di bestiame | Veeteeltbedrijf | Hodowla bydła | Fazenda Pecuária | Животноводческая ферма | 가축 농장 | 畜牧场 | 畜牧農場 |
| forest（伐採場） | 伐採場 | `INDUSTRIES_FOREST_NAME` | Holzfällerlager | Campamento maderero | Camp de bûcherons | Campo di disboscamento | Houthakkerskamp | Poręba | Acampamento de Madeireira | Лесозаготовительное предприятие | 벌채용 캠프 | 伐木厂 | 伐木營地 |
| coal mine | 炭鉱 | `INDUSTRIES_COAL_MINE_NAME` | Kohlebergwerk | Mina de carbón | Mine de charbon | Miniera di carbone | Steenkolenmijn | Kopalnia węgla | Mina de Carvão | Угольная шахта | 석탄 광산 | 煤矿场 | 煤礦場 |

- goods cargo: 貨物全体（cargo）でなく、本・衣類・工具・食料などの種別。初めて出る所には例を添える（英語にもある）

変えた語（言語・元の訳 → 使う訳・理由）:

- cargo・it: Tipologia → carico。「Tipologia」は「種類」。ほかの項目は carico（根拠の msgid: `layer-infrastructure-areas⟂Cargo`）
- goods cargo・it: Merci → merci generiche。「merci」だけでは貨物全体とも読める（根拠の msgid: `STATIONS_RAIL_MODULAR_PLATFORM_CARGO_A_GOODS_NAME`）
- goods cargo・pl: Towarowy → produkty。「Towarowy」は「貨物の」という形容詞（根拠の msgid: `WAREHOUSE_GOODS_NAME`）
- bulk cargo・pl: Węglarka → towary sypkie。「Węglarka」は貨車の種類の名前（AoM で決めた）

### ウィンドウの名前と、msgid の一部の語

msgid のあるものは、その訳の中の語（「…を開く」「…を表示」などを除き、頭の大文字は文に合わせた。数と格は辞書の形に直したものがある）。zh_TW の停留所だけは「Cannot add stop.」などの 停靠站（バニラは 停靠站 69、站牌 25、停留點 19 と混ざる。路線の停車地には 停靠站 が合う）。msgid が「—」の 3 つはバニラに項目が無いので、同じ形で **AoM で決めた**。車庫を種類で言い分けないときは、上の depot の語でよい。

| en | ja | msgid | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| line window | 路線ウィンドウ | `Open Line Window` | Linienfenster | ventana de la línea | fenêtre ligne | finestra linea | lijnvenster | okno linii | janela de linhas | окно «Маршруты» | 노선 창 | 线路窗口 | 路線視窗 |
| vehicle window | 車両ウィンドウ | `Open Vehicle Window` | Fahrzeugfenster | ventana del vehículo | fenêtre véhicule | finestra veicolo | voertuigvenster | okno pojazdu | janela de veículos | окно «Транспорт» | 운송 수단 창 | 载具窗口 | 車輛視窗 |
| depot window | 車庫のウィンドウ | `Open Depot Window` | Depotfenster | ventana del depósito | fenêtre dépôt | finestra deposito | depotvenster | okno bazy | janela de pátios | окно «Депо» | 차고지 창 | 载具仓库窗口 | 倉庫視窗 |
| stop（路線の停留所、バス・トラムの停留所） | 停留所 | `Delete Stop` | Haltestelle | parada | arrêt | fermata | halte | przystanek | parada | остановка | 역 | 站点 | 停靠站 |
| rail depots | 鉄道の車庫 | `Show Train Depots` | Zugdepots | depósitos de trenes | dépôts ferroviaires | depositi ferroviari | treindepots | lokomotywownie | pátios de trens | железнодорожные депо | 열차 차고지 | 列车车库 | 鐵路倉庫 |
| road depots | 道路の車庫 | `Show Road Depots` | Strassendepots | depósitos de carretera | dépôts routiers | depositi stradali | rijwegdepots | bazy samochodowe | pátios viários | стоянки | 도로 차고지 | 道路载具仓库 | 道路倉庫 |
| tram depots | トラムの車庫 | `Show Tram Depots` | Tramdepots | depósitos de tranvías | dépôts de tramways | depositi tranviari | tramdepots | zajezdnie tramwajowe | pátios de bondes | трамвайные депо | 전차 차고지 | 有轨电车车库 | 輕軌倉庫 |
| permit | 許可 | `{numPermits} Permit Used Up` | Genehmigung | permiso | permis | permesso | vergunning | pozwolenie | permissão | разрешение | 허가 | 许可证 | 許可 |
| industry window | 産業ウィンドウ | `TIP_INDUSTRIES_2` | Industriefenster | ventana de la industria | fenêtre d’industrie | finestra dell'industria | industrievenster | okno zakładu przemysłowego | janela de indústria | окно предприятия | 산업 창 | 工业窗口 | 產業視窗 |
| town window | 町ウィンドウ | `TUTORIAL_TOWN_WINDOW_TASK_NAME` | Stadtfenster | ventana de la localidad | fenêtre de la ville | finestra cittadina | stadsvenster | okno miasta | janela do município | окно городка | 마을 창 | 城镇窗口 | 城鎮視窗 |
| ship depots | 船の車庫 | `Show Ship Depots` | Schiffsdepots | depósitos de barcos | dépôts maritimes | depositi navali | scheepswerven | hangary okrętowe | pátios de navios | верфи | 선박 차고지 | 船坞 | 船舶倉庫 |
| maintenance building window | メンテナンス設備のウィンドウ | — | Wartungsgebäude-Fenster | ventana del edificio de mantenimiento | fenêtre bâtiment de maintenance | finestra edificio manutenzione | onderhoudswerkplaatsvenster | okno warsztatu konserwacyjnego | janela de edifícios de manutenção | окно «Здания техобслуживания» | 유지보수용 건물 창 | 维护设施窗口 | 維修設施視窗 |
| AoM window | AoM ウィンドウ | — | AoM-Fenster | ventana AoM | fenêtre AoM | finestra AoM | AoM-venster | okno AoM | janela AoM | окно AoM | AoM 창 | AoM 窗口 | AoM 視窗 |
| build menu | 建設メニュー | — | Baumenü | menú de construcción | menu de construction | menu di costruzione | bouwmenu | menu budowy | menu de construção | меню строительства | 건설 메뉴 | 建造菜单 | 建造選單 |

## 2. AoM で決めた語

バニラの訳に項目が無いか、別の意味でしか出てこない語。

### 時代と文化圏

| en | ja | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| cultural region | 文化圏 | Kulturraum | región cultural | région culturelle | area culturale | cultuurregio | krąg kulturowy | região cultural | культурный регион | 문화권 | 文化圈 | 文化圈 |
| Europe / North America / Japan | 欧州／北米／日本 | Europa / Nordamerika / Japan | Europa / Norteamérica / Japón | Europe / Amérique du Nord / Japon | Europa / Nord America / Giappone | Europa / Noord-Amerika / Japan | Europa / Ameryka Północna / Japonia | Europa / América do Norte / Japão | Европа / Северная Америка / Япония | 유럽 / 북미 / 일본 | 欧洲 / 北美 / 日本 | 歐洲 / 北美 / 日本 |
| era | 時代 | Epoche | época | époque | epoca | tijdperk | epoka | época | эпоха | 시대 | 时代 | 時代 |
| decade | 年代 | Jahrzehnt | década | décennie | decennio | decennium | dekada | década | десятилетие | 연대 | 年代 | 年代 |
| era introduction | 時代紹介 | Zeitporträt | presentación de la época | présentation de l’époque | presentazione dell'epoca | tijdsbeeld | portret epoki | apresentação da época | обзор эпохи | 시대 소개 | 时代介绍 | 時代介紹 |
| background | 時代背景・背景 | Hintergrund | contexto | contexte | contesto | achtergrond | tło | contexto | предыстория | 배경 | 背景 | 背景 |
| changes to the game | ゲームシステムの変化 | Änderungen im Spiel | cambios en el juego | changements dans le jeu | cambiamenti nel gioco | veranderingen in het spel | zmiany w grze | mudanças no jogo | изменения в игре | 게임의 변화 | 游戏变化 | 遊戲變化 |
| event | 出来事 | Ereignis | acontecimiento | événement | evento | gebeurtenis | wydarzenie | acontecimento | событие | 사건 | 事件 | 事件 |
| outlook | 見通し | Ausblick | perspectiva | perspective | prospettiva | vooruitblik | perspektywa | perspectiva | взгляд вперед | 전망 | 展望 | 展望 |
| vanilla | バニラ | Vanilla | vanilla | vanilla | vanilla | vanilla | vanilla | vanilla | оригинал | 바닐라 | 原版 | 原版 |
| default | 初期設定・初期値 | Standard | por defecto | par défaut | predefinito | standaard | domyślny | padrão | по умолчанию | 기본값 | 默认 | 預設 |
| level 12 / Lv12 | レベル12・Lv12 | Level 12 / Lv12 | nivel 12 / Lv12 | niveau 12 / Lv12 | livello 12 / Lv12 | niveau 12 / Lv12 | poziom 12 / Lv12 | nível 12 / Lv12 | уровень 12 / Lv12 | 레벨 12 / Lv12 | 12 级 / Lv12 | 12 級 / Lv12 |

- cultural region: Europe・North America・Japan の 3 つ。「地域」だけにしない
- decade: 書き方は §3
- outlook: 2030年代の題の頭
- vanilla: MOD なしの元のゲーム。初めて出る所に「MOD なしのゲーム」を添えてよい（※A）
- level 12 / Lv12: 英語が Lv なら Lv のまま

### 期待速度と特急料金

| en | ja | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| expected speed | 期待速度 | erwartete Geschwindigkeit | velocidad esperada | vitesse attendue | velocità attesa | verwachte snelheid | oczekiwana prędkość | velocidade esperada | ожидаемая скорость | 기대 속도 | 期望速度 | 期望速度 |
| levels off | 頭打ち | bleibt gleich | se estabiliza | se stabilise | si stabilizza | vlakt af | stabilizuje się | estabiliza | больше не растет | 더 오르지 않음 | 不再上升 | 不再上升 |
| trip speed | 速達性 | Tür-zu-Tür-Geschwindigkeit | velocidad de viaje | vitesse des trajets | velocità di viaggio | snelheid van deur tot deur | szybkość podróży | velocidade de viagem | скорость поездки | 이동 속도 | 出行速度 | 旅程速度 |
| average running speed | 走行時の平均速度 | Durchschnittsgeschwindigkeit in Fahrt | velocidad media en marcha | vitesse moyenne en marche | velocità media in marcia | gemiddelde rijsnelheid | średnia prędkość jazdy | velocidade média em movimento | средняя скорость в движении | 주행 중 평균 속도 | 平均行驶速度 | 平均行駛速度 |
| express fare | 特急料金 | Schnellzugzuschlag | suplemento de expreso | supplément express | supplemento espresso | sneltreintoeslag | dopłata ekspresowa | acréscimo expresso | надбавка за скорость | 특급 요금 | 特快附加费 | 特快附加費 |
| express | 急行 | Eilzug | expreso | express | espresso | sneltrein | pospieszny | expresso | скорый | 급행 | 快车 | 快車 |
| limited express | 特急 | Schnellzug | expreso limitado | express limité | espresso limitato | exprestrein | ekspres | expresso limitado | экспресс | 특급 | 特快 | 特快 |
| super express | 超特急 | Superschnellzug | superexpreso | super-express | superespresso | superexprestrein | superekspres | superexpresso | суперэкспресс | 초특급 | 超特快 | 超特快 |
| threshold | 基準 | Schwelle | umbral | seuil | soglia | drempel | próg | limiar | порог | 기준 | 门槛 | 門檻 |
| rate（特急の率） | 率 | Satz | porcentaje | taux | percentuale | percentage | stawka | taxa | ставка | 할증률 | 附加费率 | 附加費率 |
| surcharge（運賃の割増） | 割増 | Zuschlag | suplemento | supplément | supplemento | toeslag | dopłata | acréscimo | надбавка | 할증 | 附加费 | 附加費 |
| rating of a line / rated | 認定 | Einstufung | categoría | catégorie | categoria | indeling | kategoria | categoria | категория | 등급 판정 | 定级 | 定級 |
| lap | 1周 | Umlauf | vuelta | rotation | giro completo | ronde | pełny obieg | volta | полный круг | 1회 순환 | 一圈 | 一圈 |
| lines rated（設定） | 対象の路線 | Erfasste Linien | Líneas incluidas | Lignes concernées | Linee interessate | Meetellende lijnen | Objęte linie | Linhas incluídas | Какие маршруты | 대상 노선 | 适用线路 | 適用路線 |

- expected speed: タブの名前にもなる
- trip speed: 家から目的地までの速さ。路線の平均速度とは別。de の Reisegeschwindigkeit、nl の reissnelheid は鉄道では「停車を含む速さ」（表定速度）なので使わない
- average running speed: 停車の時間を入れない速さ。特急料金の速さはこの語だけ。古い言い方（average speed with stops、停車込みの平均速度）に戻さない
- express fare: 急行・特急・超特急をまとめた機能の名前
- express: 3 段のいちばん下。路線の格の名前なので、トラムやバスの路線にも同じ語を使う（※B）
- limited express: 3 段のまん中（※B）
- super express: 3 段のいちばん上（※B）
- threshold: 急行・特急・超特急になる速さ
- surcharge（運賃の割増）: 収入が増える側。下の「上乗せ」（費用が増える側）と分ける
- rating of a line / rated: 路線の格の認定。町の「評価」（Rating の訳）と同じ語にしない

### 運賃・物価・費用

| en | ja | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| fare（旅客の運賃） | 運賃 | Fahrpreis | tarifa | tarif | tariffa | tarief | taryfa | tarifa | тариф | 운임 | 票价 | 票價 |
| cargo fare / freight fare | 貨物の運賃 | Frachtpreis | tarifa de cargamento | tarif du fret | tariffa del carico | vrachttarief | taryfa towarowa | tarifa de carga | грузовой тариф | 화물 운임 | 货运价 | 貨運價 |
| minimum-distance fare | 最低距離運賃 | Mindeststreckenpreis | tarifa por distancia mínima | tarif de distance minimale | tariffa a distanza minima | minimumafstandstarief | taryfa za minimalny dystans | tarifa de distância mínima | тариф за минимальное расстояние | 최소 거리 운임 | 最低距离票价 | 最低距離票價 |
| minimum distance | 最低距離 | Mindeststrecke | distancia mínima | distance minimale | distanza minima | minimumafstand | minimalny dystans | distância mínima | минимальное расстояние | 최소 거리 | 最低距离 | 最低距離 |
| flat amount | 一律の額 | Pauschalbetrag | importe fijo | montant forfaitaire | importo fisso | vast bedrag | stała kwota | valor fixo | фиксированная сумма | 정액 운임 | 固定金额 | 固定金額 |
| cargo base charge | 貨物の基本料金 | Fracht-Grundpreis | tarifa base de cargamento | tarif de base du fret | tariffa base del carico | basistarief vracht | opłata podstawowa za towar | tarifa base de carga | базовая плата за груз | 화물 기본요금 | 货运基本费 | 貨運基本費 |
| price index | 物価指数 | Preisindex | índice de precios | indice des prix | indice dei prezzi | prijsindex | indeks cen | índice de preços | индекс цен | 물가 지수 | 物价指数 | 物價指數 |
| wage index | 人件費指数 | Lohnindex | índice de salarios | indice des salaires | indice dei salari | loonindex | indeks płac | índice de salários | индекс зарплат | 임금 지수 | 工资指数 | 工資指數 |
| prices / wages | 物価／賃金 | Preise / Löhne | precios / salarios | prix / salaires | prezzi / salari | prijzen / lonen | ceny / płace | preços / salários | цены / зарплаты | 물가 / 임금 | 物价 / 工资 | 物價 / 工資 |
| 1900 money | 1900年の額 | in Preisen von 1900 | en dinero de 1900 | en prix de 1900 | ai prezzi del 1900 | in prijzen van 1900 | w cenach z 1900 r. | em valores de 1900 | в ценах 1900 г. | 1900년 금액 | 1900 年价格 | 1900 年價格 |
| crew cost | 乗務員の固定費 | Personalkosten | coste de personal | coût du personnel | costo del personale | personeelskosten | koszt załogi | custo da tripulação | расходы на экипаж | 승무원 비용 | 乘务员费用 | 乘務員費用 |
| surcharge（経年劣化の上乗せ） | 上乗せ | Aufschlag | recargo | surcoût | sovrapprezzo | meerkosten | narzut | custo extra | доплата | 추가 비용 | 老化加收 | 老化加收 |
| sale price | 売却額 | Verkaufspreis | precio de venta | prix de revente | prezzo di vendita | verkoopprijs | cena sprzedaży | preço de venda | цена продажи | 판매 가격 | 出售价 | 賣出價 |
| refund | 費用を返す | erstatten | reembolsar | rembourser | rimborsare | terugbetalen | zwrócić | reembolsar | вернуть | 환불 | 退还 | 退還 |
| ageing | 経年劣化 | Alterung | envejecimiento | vieillissement | invecchiamento | veroudering | starzenie się | envelhecimento | старение | 노후화 | 老化 | 老化 |
| lifespan | 耐用年数 | Lebensdauer | vida útil | durée de vie | durata | levensduur | okres trwałości | vida útil | срок службы | 수명 | 使用寿命 | 使用年限 |
| transport mode | 輸送手段 | Verkehrsmittel | medio de transporte | mode de transport | mezzo di trasporto | vervoermiddel | środek transportu | meio de transporte | вид транспорта | 교통수단 | 运输方式 | 運輸方式 |

- fare（旅客の運賃）: 貨物の運賃は次の行
- cargo fare / freight fare: de は、運賃と料金の複合語だけ Fracht-、ほかの貨物は Güter（バニラの語）
- surcharge（経年劣化の上乗せ）: 費用が増える側。zh は express fare の 附加费 と分けた
- lifespan: バニラの「Lifetime Reached」「{total} of Lifetime」の中の語

### 町の成長

| en | ja | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| town experience | 町の経験値 | Stadterfahrung | experiencia de la localidad | expérience de la ville | esperienza della cittadina | stadservaring | doświadczenie miasta | experiência do município | опыт города | 마을 경험치 | 城镇经验值 | 城鎮經驗值 |
| bonus | ボーナス・ご褒美 | Prämie | bonificación | bonus | bonus | bonus | bonus | bônus | премия | 보너스 | 加成 | 獎勵 |
| worker bonus | 労働者のボーナス | Arbeiterbonus | bonificación por trabajadores | bonus de travailleurs | bonus lavoratori | arbeidersbonus | bonus za robotników | bônus de trabalhadores | премия за работников | 근로자 보너스 | 工人加成 | 工人獎勵 |
| penalty | ペナルティ | Malus | penalización | pénalité | penalità | nadeel | kara | penalidade | штраф | 페널티 | 负面效果 | 負面效果 |
| prosperity | 豊かさ | Wohlstand | prosperidad | prospérité | prosperità | welvaart | dobrobyt | prosperidade | благополучие | 풍요 | 繁荣 | 繁榮 |
| demand slot | 需要の枠 | Nachfrageplatz | hueco de demanda | emplacement de demande | posto di domanda | vraagplek | miejsce popytu | vaga de demanda | место для запроса | 수요 칸 | 需求栏位 | 需求欄位 |
| delivered steadily | 安定して届く | regelmässig geliefert | entregado con regularidad | livré régulièrement | consegnato con regolarità | regelmatig bezorgd | dostarczane regularnie | entregue com regularidade | доставляется стабильно | 꾸준히 배송 | 稳定送达 | 穩定送達 |
| town pyramid | 町のピラミッド | Städtepyramide | pirámide de localidades | pyramide des villes | piramide delle cittadine | stedenpiramide | piramida miast | pirâmide de municípios | пирамида городов | 마을 피라미드 | 城镇金字塔 | 城鎮金字塔 |
| unlock / unlocked | 解禁 | freischalten | desbloquear | débloquer | sbloccare | ontgrendelen | odblokować | desbloquear | открыть | 해금 | 解锁 | 解鎖 |
| town growth | 町の成長 | Stadtwachstum | crecimiento de la localidad | croissance des villes | crescita cittadina | groei stad | rozwój miasta | crescimento do município | рост города | 마을 성장 | 城镇增长 | 城鎮發展 |

- town experience: XP と略さない（zh は 经验值・經驗值）
- bonus: de の「Bonus」だけの形はパーク、pl の「Premia」と ru の「Бонус」はブースターの訳なので使わない（de の複合語の …bonus はよい）。zh_CN は、効果の上乗せは 加成（バニラの Bonuses と同じ）。1 回きりの褒美（reward）だけ 奖励
- penalty: ゲームの仕組み。刑や、お金を取られる意味の語（Geldstrafe、multa、amende、boete）にしない。お金を取られる意味もある ru の штраф と pl の kara は、ゲームの減点の語として通じるので例外として使う。zh_TW は、繁体字の「懲ばつ」の 2 字目（日本語と同じ字）が単体テスト（tests/core/meta_test.lua）で禁じられているので、訳の文にも使わない（※C）
- unlock / unlocked: ko はバニラの 잠금 해제 より短い語にした
- town growth: バニラの「Town Growth: +{percent}」の中の語

### 生鮮貨物

| en | ja | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| perishable cargo / fresh cargo | 生鮮貨物 | verderbliche Güter | cargamento perecedero | fret périssable | carico deperibile | bederfelijke vracht | towary łatwo psujące się | carga perecível | скоропортящийся груз | 신선 화물 | 生鲜货物 | 生鮮貨物 |
| freshness | 鮮度 | Frische | frescura | fraîcheur | freschezza | versheid | świeżość | frescor | свежесть | 신선도 | 新鲜度 | 新鮮度 |
| deadline | 期限 | Frist | plazo | délai de livraison | termine | deadline | termin | prazo | срок | 마감 시간 | 期限 | 期限 |
| late items / past the deadline | 期限切れ | Frist abgelaufen | fuera de plazo | échéance expirée | termine scaduto | deadline verlopen | termin minął | prazo vencido | срок истек | 마감 시간 만료 | 已过期限 | 期限已過 |
| strawberries | いちご | Erdbeeren | fresas | fraises | fragole | aardbeien | truskawki | morangos | клубника | 딸기 | 草莓 | 草莓 |
| strawberry farm | いちご農園 | Erdbeerfarm | granja de fresas | ferme de fraises | piantagione di fragole | aardbeienplantage | plantacja truskawek | fazenda de morangos | клубничная ферма | 딸기 농장 | 草莓农场 | 草莓農場 |

- perishable cargo / fresh cargo: 英語は 2 通りだが、訳は 1 つ
- deadline: バニラの「Deadline Expired」に合わせた（ru は срок、zh_CN は短い 期限）
- strawberry farm: バニラのココナッツ農園の名前の形

### 産業のアップグレード・閉鎖・誘致

| en | ja | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| industry upgrades | 産業のアップグレード | Industrie-Upgrades | mejoras de la industria | améliorations de l’industrie | miglioramenti dell'industria | industrie-upgrades | ulepszenia zakładu | melhorias da indústria | улучшения предприятия | 산업 업그레이드 | 工业升级 | 產業升級 |
| pollution control | 公害対策 | Emissionsminderung | control de polución | réduction de la pollution | controllo dell'inquinamento | vervuilingsbeperking | redukcja zanieczyszczeń | controle de poluição | снижение загрязнения | 공해 대책 | 污染治理 | 汙染防治 |
| output boost / boost | 増産 | Produktionssteigerung | aumento de producción | hausse de production | aumento di produzione | productieverhoging | zwiększenie produkcji | aumento de produção | рост производства | 증산 | 增产 | 增產 |
| storage / bigger storage | 在庫の増強 | Lagererweiterung | ampliación de existencias | extension des stocks | ampliamento delle scorte | voorraaduitbreiding | zwiększenie zapasów | ampliação do estoque | расширение запасов | 재고 확충 | 库存扩充 | 庫存擴充 |
| trade volume | 取引量 | Handelsvolumen | volumen comercial | volume d’échanges | volume di scambi | handelsvolume | wolumen handlu | volume comercial | объем торговли | 거래량 | 交易量 | 交易量 |
| required trade volume | 必要取引量 | nötiges Handelsvolumen | volumen comercial necesario | volume d’échanges requis | volume di scambi richiesto | vereist handelsvolume | wymagany wolumen handlu | volume comercial necessário | нужный объем торговли | 필요 거래량 | 所需交易量 | 所需交易量 |
| trade record | 取引実績 | Handelshistorie | historial comercial | historique des échanges | storico degli scambi | handelshistorie | historia handlu | histórico comercial | история торговли | 거래 실적 | 交易记录 | 交易記錄 |
| production capacity | 生産能力 | Produktionskapazität | capacidad de producción | capacité de production | capacità produttiva | productiecapaciteit | zdolność produkcyjna | capacidade de produção | производственная мощность | 생산 능력 | 产能 | 產能 |
| {n} years of capacity | {n}年分（取引量・生産能力） | {n} Jahresmengen der Produktionskapazität | {n} años de capacidad de producción | {n} ans de capacité de production | {n} anni di capacità produttiva | {n} jaar productiecapaciteit | zdolność produkcyjna z {n} lat | {n} anos de capacidade de produção | объем производства за {n} г. | {n}년 치 생산 능력 | {n} 年的产能 | {n} 年的產能 |
| worker capacity | 労働者の定員 | Arbeiterplätze | capacidad de trabajadores | capacité de travailleurs | capacità di lavoratori | arbeiderscapaciteit | liczba miejsc dla robotników | capacidade de trabalhadores | вместимость работников | 근로자 수용력 | 工人容量 | 工人容量 |
| fit / install | 設置・導入 | einbauen | instalar | installer | installare | installeren | zainstalować | instalar | установить | 설치 | 安装 | 安裝 |
| fitting cost | 設置費 | Einbaukosten | coste de instalación | coût d’installation | costo di installazione | installatiekosten | koszt instalacji | custo de instalação | стоимость установки | 설치비 | 安装费 | 安裝費 |
| level up / level down | レベルを上げる／下げる | Level erhöhen / senken | subir / bajar de nivel | monter / baisser d’un niveau | aumentare / ridurre il livello | niveau verhogen / verlagen | podnieść / obniżyć poziom | subir / baixar de nível | повысить / понизить уровень | 레벨 올리기 / 내리기 | 升级 / 降级 | 升級 / 降級 |
| rebuild | 建て替え | Umbau | reconstrucción | reconstruction | ricostruzione | verbouwing | przebudowa | reconstrução | перестройка | 재건축 | 改建 | 改建 |
| raw industries | 原料産業 | Rohstoffindustrien | industrias de materias primas | industries de matières premières | industrie di materie prime | grondstofbedrijven | zakłady surowcowe | indústrias de matérias-primas | сырьевые предприятия | 원료 산업 | 原料工业 | 原料產業 |
| processing industries / works | 加工産業・加工の工場 | Verarbeitungsindustrien | industrias de transformación | industries de transformation | industrie di trasformazione | verwerkingsbedrijven | zakłady przetwórcze | indústrias de transformação | перерабатывающие предприятия | 가공 산업 | 加工工业 | 加工產業 |
| furnace works | 炉を使う工場 | Ofenbetriebe | fábricas con hornos | usines à fours | fabbriche con forni | ovenbedrijven | zakłady z piecami | fábricas com fornos | заводы с печами | 가마·용광로 공장 | 熔炉工厂 | 熔爐工廠 |
| food, textile and paper works | 食品・繊維・紙の工場 | Lebensmittel-, Textil- und Papierfabriken | fábricas de alimentos, textiles y papel | usines alimentaires, textiles et papetières | fabbriche alimentari, tessili e cartarie | voedsel-, textiel- en papierfabrieken | zakłady spożywcze, włókiennicze i papiernicze | fábricas de alimentos, têxteis e papel | пищевые, текстильные и бумажные фабрики | 식품·섬유·제지 공장 | 食品、纺织和造纸厂 | 食品、紡織與造紙廠 |
| woodworking works | 木工の工場 | Holzverarbeitungsbetriebe | fábricas de madera | usines de bois | fabbriche del legno | houtbedrijven | zakłady drzewne | fábricas de madeira | деревообрабатывающие заводы | 목공 공장 | 木材加工厂 | 木材加工廠 |
| machinery works | 機械の工場 | Maschinenfabriken | fábricas de maquinaria | usines de machines | fabbriche di macchinari | machinefabrieken | zakłady maszynowe | fábricas de máquinas | машиностроительные заводы | 기계 공장 | 机械工厂 | 機械工廠 |
| automatic extension | 自動拡張 | automatische Erweiterung | ampliación automática | extension automatique | espansione automatica | automatische uitbreiding | automatyczna rozbudowa | expansão automática | автоматическое расширение | 자동 확장 | 自动扩张 | 自動擴張 |
| close (an industry) | 閉鎖する | stilllegen | cerrar | fermer | chiudere | sluiten | zamknąć | fechar | закрыть | 폐쇄 | 关闭 | 關閉 |
| attract an industry | 誘致する | Industrie ansiedeln | atraer una industria | implanter une industrie | attirare un'industria | industrie aantrekken | sprowadzić zakład | atrair uma indústria | привлечь предприятие | 산업 유치 | 引进工业 | 引進產業 |
| industry attraction | 産業の誘致 | Industrieansiedlung | atracción de industrias | implantation d’industries | attrazione di industrie | industrie aantrekken | sprowadzanie zakładów | atração de indústrias | привлечение предприятий | 산업 유치 | 工业引进 | 產業引進 |
| edge of town | 町の外れ | Stadtrand | afueras de la localidad | périphérie de la ville | periferia della cittadina | rand van de stad | obrzeża miasta | periferia do município | окраина города | 마을 외곽 | 城镇边缘 | 城鎮邊緣 |
| base amount | 基準額 | Grundbetrag | importe base | montant de base | importo base | basisbedrag | kwota bazowa | valor base | базовая сумма | 기준 금액 | 基准金额 | 基準金額 |

- industry upgrades: 「Headquarters Upgrades」の訳の語に合わせた（de だけ Upgrades）
- pollution control: fr の短い欄は antipollution。dépollution は清掃工場（Station de dépollution）と重なるので使わない
- output boost / boost: バニラのブースター（Booster の訳）と同じ語にしない
- trade volume: 出荷した産物の個数
- {n} years of capacity: 量の言い方（{n} 年間に作れる個数）。zh の「年份」は「何年という年」の意味なので使わない
- processing industries / works: works は「工場」。作業・工事と訳さない
- automatic extension: 産業が自分で大きくなること。在庫の増強と同じ語にしない
- close (an industry): 名詞はバニラの Industry Closing。de のボタンだけ、ウィンドウを閉じる Schliessen と分けて stilllegen
- industry attraction: パークのタブの名前

### 公害・車両・設備

| en | ja | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| pollution factor | 公害の係数 | Verschmutzungsfaktor | factor de polución | facteur de pollution | fattore di inquinamento | vervuilingsfactor | współczynnik zanieczyszczenia | fator de poluição | коэффициент загрязнения | 공해 계수 | 污染系数 | 汙染係數 |
| multiplier | 倍率 | Multiplikator | multiplicador | multiplicateur | moltiplicatore | vermenigvuldiger | mnożnik | multiplicador | множитель | 배율 | 倍率 | 倍率 |
| drive（駆動方式） | 駆動方式 | Antriebsart | tipo de propulsión | type de motorisation | tipo di propulsione | aandrijving | rodzaj napędu | tipo de propulsão | тип двигателя | 동력 방식 | 动力类型 | 動力類型 |
| combustion | 内燃機関・内燃 | Verbrennungsmotor | combustión | thermique | a combustione | verbrandingsmotor | spalinowy | a combustão | ДВС | 내연 기관 | 内燃 | 內燃 |
| exhaust | 排ガス | Abgase | gases de escape | gaz d’échappement | gas di scarico | uitlaatgassen | spaliny | gases de escapamento | выхлопные газы | 배기가스 | 尾气 | 廢氣 |
| exhaust rules | 排ガス規制 | Abgasnormen | normas de emisiones | normes d’échappement | norme sui gas di scarico | uitlaatgasnormen | normy spalin | normas de emissão | нормы выхлопа | 배기가스 규제 | 尾气排放标准 | 廢氣排放標準 |
| dust | 粉じん | Staub | polvo | poussière | polvere | stof | pył | poeira | пыль | 분진 | 粉尘 | 粉塵 |
| open bulk wagon | バラ積みの貨車 | offener Schüttgutwagen | vagón abierto a granel | wagon-tombereau | vagone aperto per merci sfuse | open bulkwagon | węglarka | vagão aberto a granel | открытый вагон для сыпучих грузов | 무개 벌크 화차 | 散货敞车 | 散裝敞車 |
| dump truck | ダンプ | Kipper | camión volquete | camion-benne | autocarro ribaltabile | kiepwagen | wywrotka | caminhão basculante | самосвал | 덤프트럭 | 自卸卡车 | 傾卸卡車 |
| clean type | 低公害型 | emissionsarmer Typ | tipo de baja polución | type peu polluant | tipo a basso inquinamento | vervuilingsarm type | typ niskoemisyjny | tipo de baixa poluição | малозагрязняющий тип | 저공해형 | 低污染型 | 低汙染型 |
| {1} (clean) | {1}（低公害型） | {1} (emissionsarm) | {1} (eco) | {1} (peu polluant) | {1} (eco) | {1} (eco) | {1} (niskoemisyjny) | {1} (eco) | {1} (эко) | {1}(저공해형) | {1}（低污染型） | {1}（低汙染型） |
| standard type | 標準型 | Standardtyp | tipo estándar | type standard | tipo standard | standaardtype | typ standardowy | tipo padrão | стандартный тип | 표준형 | 标准型 | 標準型 |
| clean depot | 低公害型の車庫 | emissionsarmes Depot | depósito de baja polución | dépôt peu polluant | deposito a basso inquinamento | vervuilingsarm depot | niskoemisyjna baza | pátio de baixa poluição | малозагрязняющее депо | 저공해형 차고지 | 低污染载具仓库 | 低汙染倉庫 |
| clean maintenance building | 低公害型のメンテナンス設備 | emissionsarmes Wartungsgebäude | edificio de mantenimiento de baja polución | bâtiment de maintenance peu polluant | edificio manutenzione a basso inquinamento | vervuilingsarme onderhoudswerkplaats | niskoemisyjny warsztat konserwacyjny | edifício de manutenção de baixa poluição | малозагрязняющее здание техобслуживания | 저공해형 유지보수용 건물 | 低污染维护设施 | 低汙染維修設施 |
| ship rework | 船の見直し | Überarbeitung der Schiffe | rediseño de los barcos | refonte des navires | riprogettazione delle navi | herziening van de schepen | zmiany w statkach | reformulação dos navios | изменения судов | 선박 개편 | 船舶改版 | 船舶改版 |
| container yard | コンテナヤード | Containerterminal | patio de contenedores | terminal à conteneurs | terminal container | containerterrein | plac kontenerowy | pátio de contêineres | контейнерная площадка | 컨테이너 야드 | 集装箱堆场 | 貨櫃場 |
| container ship | コンテナ船 | Containerschiff | portacontenedores | porte-conteneurs | nave portacontainer | containerschip | kontenerowiec | navio porta-contêineres | контейнеровоз | 컨테이너선 | 集装箱船 | 貨櫃船 |
| small ships | 小型船 | kleine Schiffe | barcos pequeños | petits navires | navi piccole | kleine schepen | małe statki | navios pequenos | маленькие суда | 소형 선박 | 小型船舶 | 小型船舶 |
| large ships | 大型船 | grosse Schiffe | barcos grandes | grands navires | navi grandi | grote schepen | duże statki | navios grandes | большие суда | 대형 선박 | 大型船舶 | 大型船舶 |
| landing（船着場） | 船着場 | Anlegestelle | embarcadero | débarcadère | approdo | aanmeerplek | nabrzeże | cais | пристань | 선착장 | 停靠点 | 靠岸區 |
| tanker | タンカー | Tanker | petrolero | pétrolier | petroliera | tanker | tankowiec | navio-tanque | танкер | 유조선 | 油轮 | 油輪 |
| bulk carrier | ばら積み船 | Massengutfrachter | granelero | vraquier | nave portarinfuse | bulkcarrier | masowiec | graneleiro | балкер | 벌크선 | 散货船 | 散裝船 |
| fishing boat | 漁船 | Fischerboot | barco pesquero | bateau de pêche | peschereccio | vissersboot | kuter rybacki | barco de pesca | рыболовное судно | 어선 | 渔船 | 漁船 |
| Small Ferry | 小型連絡船 | Kleine Fähre | Transbordador pequeño | Petit ferry | Piccolo traghetto | Kleine veerboot | Mały prom | Balsa Pequena | Малый паром | 소형 연락선 | 小型渡轮 | 小型渡輪 |
| Motor Launch | 快速艇 | Motorboot | Lancha motora | Vedette à moteur | Motolancia | Motorboot | Motorówka | Lancha a Motor | Моторный катер | 쾌속정 | 快艇 | 快艇 |
| metro / subway | 地下鉄 | U-Bahn | metro | métro | metropolitana | metro | metro | metrô | метро | 지하철 | 地铁 | 地鐵 |
| high-speed rail | 高速鉄道 | Hochgeschwindigkeitsbahn | alta velocidad ferroviaria | train à grande vitesse | alta velocità ferroviaria | hogesnelheidsspoor | kolej dużych prędkości | trem de alta velocidade | высокоскоростная железная дорога | 고속철도 | 高速铁路 | 高速鐵路 |
| private car | 自家用車 | Auto | coche | voiture | auto | auto | samochód | carro | автомобиль | 자가용 | 私家车 | 私家車 |

- combustion: バニラには Diesel しか無い。ガソリンとディーゼルをまとめた語
- {1} (clean): {1} はバニラの設備の名前。設備によって性が違うので、ru は「тип」を添える
- small ships: バニラの船着場の説明（STATIONS_WATER_SMALL_PIER_DESCRIPTION）の中の語に合わせた
- large ships: バニラの「No path for big ships.」・船着場の説明の中の語に合わせた
- landing（船着場）: 同じ説明の中の語（ko は 상륙장 より船の語の 선착장）
- Small Ferry: AoM が足した船の名前
- Motor Launch: AoM が足した船の名前
- metro / subway: fr のライトレール（Métro léger）と取り違えない
- private car: バニラの「Cars」の訳の語。「private」を強めるときだけ形容詞を足す

### 数と量の語

| en | ja | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| item（貨物 1 個） | 1個・個数 | Einheit | unidad | unité | unità | eenheid | sztuka | unidade | единица | 개 | 件 | 件 |
| ship / shipped（産業から運び出す） | 出荷する・運び出す | versenden | enviar | expédier | spedire | verzenden | wysyłać | enviar | отправлять | 출하 | 运出 | 運出 |
| million | 百万 | Million | millón / millones | million | milione / milioni | miljoen | milion / mln | milhão / milhões | миллион / млн | 만 | 万 | 萬 |
| billion | 10億 | Milliarde | mil millones | milliard | miliardo / miliardi | miljard | miliard / mld | bilhão / bilhões | миллиард / млрд | 억 | 亿 | 億 |
| trillion | 1兆 | Billion | billón / billones | billion | mille miliardi | biljoen | bilion / bln | trilhão / trilhões | триллион / трлн | 조 | 万亿 | 兆 |

- item（貨物 1 個）: 貨物の数え方。バニラの実績の文（unidades de cargamento、unités de fret、sztuk towarów、ед. груза、件貨物）に合わせた。de のバニラは Artikel・Gütereinheiten と揺れるので Einheit に決めた。車両の台数には使わない
- ship / shipped（産業から運び出す）: 動詞の ship。船（ships）と取り違えない。どの輸送手段でもよい
- million: ko・zh は万・億に直す（2.33 million = 233만／233万／233萬）
- billion: ヨーロッパの言語の billion／billón／bilione などは 1 兆の意味で、1000 倍ずれる
- trillion: pt_BR と ru だけ英語と同じ形。5.8 trillion → es 5,8 billones

### そのほかの語

| en | ja | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| charge / billed（代金の請求） | 請求する | berechnen | cobrar | facturer | addebitare | in rekening brengen | naliczyć / naliczane | cobrar | списывать | 청구 | 收取 | 收取 |
| company reward | 会社報酬 | Unternehmensbelohnung | recompensa de la empresa | récompense de la compagnie | ricompensa dell'azienda | bedrijfsbeloning | nagroda firmy | recompensa da empresa | награда компании | 회사 보상 | 公司奖励 | 公司獎勵 |
| petrol / gasoline | ガソリン | Benzin | gasolina | essence | benzina | benzine | benzyna | gasolina | бензин | 휘발유 | 汽油 | 汽油 |
| height（ピラミッドの高さ） | 高さ | Höhe | altura | hauteur | altezza | hoogte | wysokość | altura | высота | 높이 | 高度 | 高度 |
| railway（文の中） | 鉄道 | Eisenbahn | ferrocarril | chemin de fer | ferrovia | spoorweg | kolej | ferrovia | железная дорога | 철도 | 铁路 | 鐵路 |
| Mode（統計の表の見出し） | 輸送手段 | Verkehrsmittel | medio de transporte | Mode（表。文の中は mode de transport） | mezzo di trasporto | vervoermiddel | środek transportu | Meio（表。文の中は meio de transporte） | вид транспорта | 교통수단 | 运输方式 | 運輸方式 |
| Share（統計の表の見出し） | 割合 | Anteil | porcentaje | part | quota | aandeel | udział | parcela | доля | 비율 | 占比 | 占比 |
| None（インフレの設定のほか） | なし | Keine | Ninguno | Aucun | Nessuno | Geen | Brak | Nenhum | Нет | 없음 | 无 | 無 |

- charge / billed（代金の請求）: 会社の所持金から引かれること。割増（surcharge）とは別。de の berechnen は「計算する」とも読めるので、払う人を必ず添える（wird dir berechnet）か、fällig・anfallen を使う
- company reward: 会社のランクの報酬。バニラの文の reward の語。bonus と分ける
- petrol / gasoline: 貨物の「燃料」（Fuel）と分ける
- railway（文の中）: 「railways only」などの文の語。輸送手段の欄の Rail は §1
- Mode（統計の表の見出し）: **バニラの msgid「Mode」（de Modus、ru Режим、zh 模式）は「動作の種類」の意味。写さない**
- Share（統計の表の見出し）: **バニラの msgid「Share」（de Teilen、fr Partager、zh 分享）は「共有する」の意味。写さない**
- None（インフレの設定のほか）: §1 の de「Aus」はインフレの設定だけ。指す名詞の性に合わせてよい（de Keiner・Keines など）

### 画面の言葉

| en | ja | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| section | セクション | Bereich | sección | section | sezione | sectie | sekcja | seção | раздел | 섹션 | 部分 | 區塊 |
| tab | タブ | Registerkarte | pestaña | onglet | scheda | tab | karta | aba | вкладка | 탭 | 选项卡 | 分頁 |
| Getting started | はじめに | Start | Primeros pasos | Premiers pas | Primi passi | Aan de slag | Pierwsze kroki | Primeiros passos | Начало | 시작하기 | 入门 | 入門 |
| rule hint | ルールのヒント | Regelhinweis | consejo sobre reglas | astuce sur les règles | suggerimento sulle regole | regeltip | wskazówka o zasadach | dica de regra | подсказка о правилах | 규칙 힌트 | 规则提示 | 規則提示 |
| feature | 機能 | Funktion | función | fonctionnalité | funzione | functie | funkcja | recurso | функция | 기능 | 功能 | 功能 |
| trophy（パークのアイコン） | トロフィー | Pokal | trofeo | trophée | trofeo | beker | puchar | troféu | кубок | 트로피 | 奖杯 | 獎盃 |
| new vehicles | 新しく登場する車両 | Neue Fahrzeuge | Vehículos nuevos | Nouveaux véhicules | Nuovi veicoli | Nieuwe voertuigen | Nowe pojazdy | Veículos novos | Новый транспорт | 새로운 운송 수단 | 新载具 | 新車輛 |
| off sale | 販売終了 | nicht mehr im Verkauf | fuera de venta | fin de vente | ritirato dalla vendita | niet meer te koop | wycofane ze sprzedaży | fora de venda | снято с продажи | 판매 종료 | 停售 | 停售 |
| development / developer（設定の札） | 開発用 | Entwicklung | desarrollo | développement | sviluppo | ontwikkeling | deweloperskie | desenvolvimento | для разработки | 개발용 | 开发用 | 開發用 |

- section: バニラのウィンドウのヘルプの語（de Übersichtsbereich、ru раздел обзора、zh_CN 概览部分 など）。「カード」にしない
- tab: バニラの産業ウィンドウのヘルプの語（it は「sezione」だが、セクションと分けて scheda）
- off sale: nl の uitverkoop（安売り）にしない

### 技術の名前（公害対策・増産・在庫の増強の段）

産業ウィンドウの欄と表に出る。通知の文に `{1}` で差し込まれるので、文の途中に置いても読める名詞の形にする。

| en | ja | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Settling tanks and filters | 沈殿・ろ過設備 | Absetzbecken und Filter | Decantadores y filtros | Décanteurs et filtres | Vasche di decantazione e filtri | Bezinkbakken en filters | Osadniki i filtry | Decantadores e filtros | Отстойники и фильтры | 침전·여과 설비 | 沉淀与过滤设备 | 沉澱與過濾設備 |
| Cyclone dust collectors | サイクロン集塵機 | Zyklonabscheider | Colectores ciclónicos | Dépoussiéreurs cyclones | Depolveratori a ciclone | Cycloonafscheiders | Odpylacze cyklonowe | Coletores ciclônicos | Циклонные пылеуловители | 사이클론 집진기 | 旋风除尘器 | 旋風集塵機 |
| Electrostatic precipitators | 電気集塵機 | Elektrofilter | Precipitadores electrostáticos | Électrofiltres | Filtri elettrostatici | Elektrostatische filters | Elektrofiltry | Precipitadores eletrostáticos | Электрофильтры | 전기 집진기 | 静电除尘器 | 靜電集塵機 |
| Flue-gas desulphurisation | 排煙脱硫装置 | Entschwefelung der Rauchgase | Desulfuración de gases | Désulfuration des fumées | Desolforazione dei fumi | Rookgasontzwaveling | Odsiarczanie spalin | Dessulfuração de gases | Десульфуризация дымовых газов | 배연 탈황 장치 | 烟气脱硫装置 | 排煙脫硫裝置 |
| DeNOx and catalysts | 脱硝・触媒装置 | Entstickung und Katalysatoren | DeNOx y catalizadores | DeNOx et catalyseurs | DeNOx e catalizzatori | DeNOx en katalysatoren | Odazotowanie i katalizatory | DeNOx e catalisadores | Очистка от NOx и катализаторы | 탈질·촉매 장치 | 脱硝与催化装置 | 脫硝與觸媒裝置 |
| Advanced treatment | 高度処理 | Weitergehende Reinigung | Tratamiento avanzado | Traitement avancé | Trattamento avanzato | Geavanceerde zuivering | Zaawansowane oczyszczanie | Tratamento avançado | Глубокая очистка | 고도 처리 | 深度处理 | 高級處理 |
| Zero-emission plant | ゼロエミッション設備 | Null-Emissions-Anlage | Planta de cero emisiones | Installation zéro émission | Impianto a zero emissioni | Emissievrije installatie | Instalacja zeroemisyjna | Instalação de emissão zero | Нулевые выбросы | 제로 에미션 설비 | 零排放设备 | 零排放設備 |
| Settling ponds | 沈殿池 | Absetzteiche | Balsas de decantación | Bassins de décantation | Bacini di decantazione | Bezinkvijvers | Stawy osadowe | Lagoas de decantação | Пруды-отстойники | 침전지 | 沉淀池 | 沉澱池 |
| Dust-suppression sprays | 散水による防じん | Staubbindung durch Sprühen | Riego contra el polvo | Arrosage antipoussière | Nebulizzazione antipolvere | Sproeien tegen stof | Zraszanie przeciwpyłowe | Aspersão contra poeira | Орошение от пыли | 살수 방진 | 喷淋抑尘 | 灑水防塵 |
| Retaining walls and planting | 土留め・緑化 | Stützmauern und Bepflanzung | Muros de contención y plantación | Murs de soutènement et plantations | Muri di sostegno e piantumazione | Keermuren en beplanting | Mury oporowe i nasadzenia | Muros de contenção e plantio | Подпорные стены и посадки | 흙막이·식재 | 挡土墙与植树 | 擋土牆與植栽 |
| Topsoil conservation and restoration | 表土の保全と復元 | Oberbodenschutz und -wiederherstellung | Conservación y restauración del suelo | Conservation et restauration des sols | Conservazione e ripristino del suolo | Behoud en herstel van de bovengrond | Ochrona i odtwarzanie gleby | Conservação e restauração do solo | Сохранение и восстановление почвы | 표토 보전과 복원 | 表土保护与恢复 | 表土保育與復原 |
| Waste-water treatment plant | 排水処理設備 | Anlage zur Abwasserbehandlung | Planta de aguas residuales | Traitement des eaux usées | Trattamento delle acque reflue | Afvalwaterzuivering | Oczyszczanie ścieków | Tratamento de efluentes | Очистка сточных вод | 배수 처리 설비 | 废水处理设备 | 廢水處理設備 |
| Advanced waste-water treatment | 排水の高度処理 | Weitergehende Abwasserreinigung | Tratamiento avanzado de aguas | Traitement avancé des eaux | Trattamento avanzato delle acque | Geavanceerde waterzuivering | Zaawansowane oczyszczanie ścieków | Tratamento avançado de efluentes | Глубокая очистка сточных вод | 배수 고도 처리 | 废水深度处理 | 廢水高級處理 |
| Full spill containment | 流出防止の完備 | Vollständiger Auslaufschutz | Contención total de vertidos | Rétention totale des fuites | Contenimento totale delle perdite | Volledige lekopvang | Pełne zabezpieczenie przed wyciekami | Contenção total de vazamentos | Полная защита от утечек | 완전 유출 방지 | 全面防泄漏 | 全面防洩漏 |
| Workshop extension | 作業場の増築 | Werkstattausbau | Ampliación del taller | Agrandissement de l’atelier | Ampliamento dell'officina | Werkplaatsuitbreiding | Rozbudowa warsztatu | Ampliação da oficina | Расширение цеха | 작업장 증축 | 扩建车间 | 擴建工坊 |
| Mechanisation | 機械化 | Mechanisierung | Mecanización | Mécanisation | Meccanizzazione | Mechanisatie | Mechanizacja | Mecanização | Механизация | 기계화 | 机械化 | 機械化 |
| Mechanised lines | 流れ作業の機械化 | Mechanisierte Fertigungslinien | Cadenas mecanizadas | Chaînes mécanisées | Linee meccanizzate | Gemechaniseerde lijnen | Zmechanizowane linie | Linhas mecanizadas | Механизированные линии | 흐름 작업 기계화 | 机械化流水线 | 機械化生產線 |
| New factory hall | 工場棟の増築 | Neue Fabrikhalle | Nueva nave industrial | Nouveau hall d’usine | Nuovo capannone | Nieuwe fabriekshal | Nowa hala fabryczna | Novo galpão | Новый корпус | 공장동 증축 | 新建厂房 | 新建廠房 |
| Automation | 自動化 | Automatisierung | Automatización | Automatisation | Automazione | Automatisering | Automatyzacja | Automação | Автоматизация | 자동화 | 自动化 | 自動化 |
| Robotisation | ロボット化 | Robotisierung | Robotización | Robotisation | Robotizzazione | Robotisering | Robotyzacja | Robotização | Роботизация | 로봇화 | 机器人化 | 機器人化 |
| Lights-out factory | 無人工場 | Vollautomatische Fabrik | Fábrica sin personal | Usine sans personnel | Fabbrica senza personale | Onbemande fabriek | Fabryka bezzałogowa | Fábrica autônoma | Безлюдный завод | 무인 공장 | 无人工厂 | 無人工廠 |
| Extra furnaces | 炉の増設 | Zusätzliche Öfen | Más hornos | Fours supplémentaires | Forni aggiuntivi | Extra ovens | Dodatkowe piece | Fornos adicionais | Дополнительные печи | 노 증설 | 增设熔炉 | 增設熔爐 |
| Continuous processes | 連続式設備への転換 | Durchlaufverfahren | Procesos continuos | Procédés continus | Processi continui | Continue processen | Procesy ciągłe | Processos contínuos | Непрерывные процессы | 연속식 설비 전환 | 改用连续式设备 | 改用連續式設備 |
| Larger furnaces | 炉の大型化 | Grössere Öfen | Hornos más grandes | Fours plus grands | Forni più grandi | Grotere ovens | Większe piece | Fornos maiores | Более крупные печи | 노 대형화 | 熔炉大型化 | 熔爐大型化 |
| Workers' huts | 作業員小屋 | Arbeiterhütten | Barracones de obreros | Cabanes d’ouvriers | Baracche per operai | Arbeidershutten | Chaty robotnicze | Cabanas de operários | Рабочие бараки | 작업원 오두막 | 工人棚屋 | 工人棚屋 |
| Canteen | 食堂 | Kantine | Comedor | Cantine | Mensa | Kantine | Stołówka | Refeitório | Столовая | 구내식당 | 食堂 | 員工餐廳 |
| Company housing | 社宅 | Werkswohnungen | Viviendas de empresa | Logements d’entreprise | Alloggi aziendali | Bedrijfswoningen | Mieszkania zakładowe | Moradias da empresa | Служебное жилье | 사택 | 员工住宅 | 員工住宅 |
| Bunkhouses | 宿舎 | Wohnbaracken | Dormitorios | Dortoirs | Dormitori | Slaaphuizen | Hotele robotnicze | Alojamentos | Общежития | 숙소 | 宿舍 | 宿舍 |
| Works clinic | 診療所 | Betriebsklinik | Clínica de empresa | Dispensaire | Ambulatorio aziendale | Bedrijfskliniek | Przychodnia zakładowa | Clínica da empresa | Медпункт | 진료소 | 诊所 | 診所 |
| Staff welfare centre | 福利厚生センター | Sozialzentrum | Centro social del personal | Centre social du personnel | Centro servizi per il personale | Personeelscentrum | Centrum socjalne | Centro social dos funcionários | Социальный центр | 복리후생 센터 | 员工福利中心 | 員工福利中心 |
| Live-work district | 職住一体の街 | Wohn- und Arbeitsviertel | Barrio para vivir y trabajar | Quartier habitat-travail | Quartiere casa-lavoro | Woon-werkwijk | Osiedle praca-dom | Bairro de moradia e trabalho | Жилой и рабочий квартал | 직주일체형 거리 | 职住一体街区 | 職住合一街區 |
| Bigger stores | 倉庫の増設 | Zusätzliche Lager | Más almacenes | Entrepôts agrandis | Magazzini più grandi | Meer opslag | Większe magazyny | Mais armazéns | Увеличенные склады | 창고 증설 | 增设仓库 | 增設貨物倉庫 |

### 迷った語と理由

- ※A vanilla: 元のゲームを指す決まった語がバニラに無い。ラテン文字の言語は MOD の遊び手の間の語 vanilla をそのまま使い、ru は оригинал、zh は 原版 にした。「標準」「普通」に当たる語は、初期設定（default）・標準型・インフレ「普通」とまぎれるので避けた。
- ※B express／limited express／super express: 日本の急行・特急・超特急。各国の実在の列車の種別に当てると、段の順番か意味がずれる（fr の rapide、it の rapido は「速い」というふつうの形容詞とまぎれる）ので、es・fr・it・pt_BR は日本の列車の訳によくある「express limité」の形にした。de・nl・pl・ru・zh は、段の順に読める自国の語にした。
- ※C penalty: pl の kara と ru の штраф は刑や科料の意味もあり、「その意味の語にしない」決まりの例外。ゲームの減点の語としてふつうに通じるので使う。nl は straf- の付く語を避けて nadeel（不利）、zh は 负面效果・負面效果 にした。
- cultural region: pl は region kulturowy より広い範囲に使う krąg kulturowy（文化圏）。zh は日本語と同じ 文化圈。
- average running speed: 決まったばかりの語で、どの言語にも定まった訳が無い。「走っている間の」と分かる形にした（fr は en marche、ru は в движении）。
- express fare: de は昔の鉄道の Schnellzugzuschlag、nl は sneltreintoeslag があるので使った。zh の 加价 は「値上げ」に寄るので、割増は 附加费・附加費、特急料金は 特快附加费・特快附加費。経年劣化の費用は 老化加收 と分けた。ru と pl は「速さの割増」「特急の追加料金」に当たる形。pt_BR は tarifa だと運賃全体に読めるので acréscimo。
- trade volume: 中身は出荷した個数。「貿易」に読めないように、fr は échanges、it は scambi にした。ru の торговля・nl の handel は少し商売寄りに読める。
- pollution control: 装置の名前にも欄の名前にもなるので名詞にした。de は Emissionsminderung（騒音も含められ、emissionsarm とそろう。Emissionsschutz は法律の語で装置の名前に弱い）。fr は réduction de la pollution。ko は 방지（防止）より広い 대책。
- storage: de の Lager はバニラでは「倉庫」。在庫（Bestände）を足した Bestandserweiterung は意味が取りにくいので Lagererweiterung にした。
- trip speed: de・nl は「ドアからドアまで」の形。家から目的地までを測るので意味も合う。
- ship rework: 「見直し」が、整備（es revisión、it revisione）・建て替え（pl przebudowa）・解体（ru переработка）に読めない語にした。
- clean type: 直訳の「きれい」は掃除に読める言語が多いので「公害の少ない」の形にした。de・pl は「排出の少ない」。
- attract（誘致）: fr は attirer より「立地させる」の implanter、zh は 引进・引進。招商 は商売の募集に寄るので避けた。
- freshness・perishable cargo: 英語は perishable と fresh の 2 通り。訳は 1 つにした。zh と ko は「生鮮」、ほかは「傷みやすい」。
- wage index（人件費指数）: 英語に合わせて「賃金指数」に当たる語にした。
- vehicle maintenance（es）: revisión は車の点検・整備のふつうの語だが、設備の名前はバニラの Edificio de mantenimiento のまま。文の中で並ぶときは「la revisión en los edificios de mantenimiento」のように書く。
- light rail（zh_TW）: 輕軌鐵路 は AoM だけの言い分け。初めて出る所には「（在鐵路軌道上行駛）」を必ず添える。
- town（es・it・pt_BR・ko）: バニラが localidad・cittadina・município・마을 なので合わせる。時代紹介の実在の都市は、ふつうの「都市」の語（ciudad、città、cidade、도시）でよい。

「テレメトリ」は、訳す文の一覧に出てこないので表に無い。

## 3. 言語ごとの書き方

| | 呼びかけ | 小数点 | 桁区切り | % | 引用符 | 年代（1950s） | 時刻・そのほか |
|---|---|---|---|---|---|---|---|
| de | du（Sie でなく） | 1,5 | 1.000.000 | 5 %（改行しない空白） | „…“ | 1950er Jahre、{1}er Jahre | ß を使わず ss（Strasse、grösser） |
| es | tú | 1,5 | 1.000.000 | 5 %（改行しない空白） | «…» | años 1950、años {1} | ¿ ¡ を付ける |
| fr | vous | 1,5 | 1 000 000（改行しない空白） | 5 %（改行しない空白） | « … »（内側に改行しない空白） | années 1950、années {1} | : ; ! ? の前に改行しない空白。アポストロフィは ’ |
| it | tu | 1,5 | 1.000.000 | 5% | «…» | anni 1950、anni {1} | アポストロフィはまっすぐな '（バニラと同じ）。anni '50 と略さない（下の数の規則） |
| nl | je | 1,5 | 1.000.000 | 5% | ‘…’ | jaren 1950、jaren {1} | |
| pl | ty の形（możesz、wybierz）。Pan を使わない | 1,5 | 1 000 000（改行しない空白） | 5% | „…” | lata 1950., lata {1}. | lata 50. XX wieku は使えない（下の数の規則） |
| pt_BR | você | 1,5 | 1.000.000 | 5% | "…" | anos 1950、anos {1} | |
| ru | вы（文の中は小文字） | 1,5 | 1 000 000（改行しない空白） | 5 %（改行しない空白） | «…» | 1950-е годы、{1}-е годы | ё を使わず е（バニラは ё 99 に対し е 約 28,600）。車両の名前だけゲームのまま |
| ko | 합니다体・〜하세요 | 1.5 | 1,000,000 | 5% | "…" | 1950년대、{1}년대 | 助詞は差し込みに合わせて 을(를) のように書く。避けられる語順ならそのほうがよい |
| zh_CN | 你 | 1.5 | 1,000,000 | 5% | “…”、本の題と法律の名前は《…》 | 1950 年代、{1} 年代 | 句読点は全角。字の間に ASCII の空白 1 つ（バニラは混ざる） |
| zh_TW | 你 | 1.5 | 1,000,000 | 5% | 「…」、本の題と法律の名前は《…》 | 1950年代、{1}年代 | 句読点は全角。公害は「汙染」（汙 の字）、台は「台」 |

金額の $ と略記（統計のタブ、キー money_*）: 前 = it・nl・pt_BR・ko・zh_CN・zh_TW（$2,28 mln）、後ろ = de・es・fr・pl・ru（2,28 Mio. $）。間を空ける所は U+00A0（空けないのは、fr の略記と $（M$）、it・nl の千（K・k）、ko・中国語の略記）。文の中の金額（1.900 $）も同じ。産業ウィンドウの額は、バニラの画面に合わせてどの言語も $ が前（コードが作る）。

根拠（小数点・桁区切り・%）: ゲームが数字の整形に使うとみられる ICU 61（ゲームの外で呼んだ値）と、de の画面（「$5.433.758」「0 %」）。2026-12-24。桁区切りはどの言語も 4 桁から。コードが作る数字は `content/core/number.lua` が同じ決め（テストで照らす）。

根拠（ほかの列）: 呼びかけは base.mo の数え方。de は du 277・Sie 177（規約の文など）、ru は вы 115・ты 37。引用符は、fr・pl・ru・zh_CN・zh_TW はバニラの形。de・es・it のバニラはまっすぐな " 、nl はまっすぐな ' が多いが、各国の印刷の形に決めた（AoM で決めた）。ko・pt_BR はバニラと同じまっすぐな " 。

### 数の規則（点検で落ちる。必ず守る）

`tools/locale.lua` は、英語の文と訳の文の数を比べて、違うとエラーで止める。この節は、点検の直し（ブランチ i18n-code）が入った後の形で書く。

ラテン文字の言語と ru は、**数字の並び**（桁区切りと小数点で切った 0〜9 のかたまり）が英語と同じこと:

- 英語が数字で書いた数は数字で、つづり（two、eighteen）で書いた数はつづりで書く。
- 年は 4 桁のまま（it の anni ’50、pl の lata 50. XX wieku、de の 50er は落ちる）。
- 英語に桁区切りがある数は、訳でも区切る（1,000 → 1.000 か 1 000。1000 は落ちる）。英語に無い桁を足さない（8 billion を es「8000 millones」としない。「8 mil millones」）。
- 序数の数字を足さない（First World War を de「1. Weltkrieg」と書かず「Erster Weltkrieg」）。

**世紀**だけは例外で、その言語のふつうの書き方にする: es・fr・it・pl・pt_BR・ru はローマ数字（siglo XX、XXe siècle、XX secolo、XX wiek、século XX、XX век）、de は 20. Jahrhundert、nl は 20e eeuw、ko は 20세기、zh_CN は 20世纪、zh_TW は 20世紀。英語が nineteenth century のようにつづりで書いた所も同じ（XIX、19.、19세기、19世纪）。

ko・zh は、**数の値**で比べる:

- 万・億に直す。2.33 million = 233만／233万／233萬、44 million = 4400万。1,234 のような小さい数は英語のまま。
- 月の名前は数字で書く。9 October 1875 = 1875年10月9日、1875년 10월 9일。
- つづりの小さい数（twelve、eighteen）は、数字でも漢数字・固有の数え方でもよい。

どの言語でも:

- 倍率は「×1,5」の形（英語の x1.5 の x は × にする）。x の後ろに空白を置かない。

### 差し込みと、数で形が変わる語

- `{1}` の中身は、名前・年・数のどれか。ゲームの複数形の仕組みは使えないので、数で形が変わる言語（とくに ru・pl）は「Поезда: {1}」「Pojazdy: {1}」のように、名詞を先に出してコロンと数にする。
  - 「{1} more towns」→ ru「Еще города: {1}」、pl「Pozostałe miasta: {1}」
  - 「{1} years」→ ru「{1} г.」「лет: {1}」、pl「lata: {1}」。バニラは ru「{years} года」、pl「{years} lata/lat」。長い文では「срок службы (лет): {1}」のように単位を括弧に入れる
  - 「last {1} months」→ ru「за последние месяцы: {1}」、pl「ostatnie miesiące: {1}」
- 町や産業の名前の `{1}` は変化しない。前に普通名詞を置いて格を受ける（ru「в городе {1}」、pl「w mieście {1}」、de「in {1}」）。冠詞が要る言語は、差し込みの前に冠詞を付けない形にする（「Industrie: {2}」）。
- 産業の種類の `{2}`（「The {2} attracted to {1} has been built.」）も性が分からない。es・fr・it・pt_BR は過去分詞を差し込みに合わせず、「Industria: {2}」のような形にする。
- `{n}` の組・改行の数・頭と終わりの空白は、英語と同じにする。

### 長さ

- 短い文（英語が 15 字以下のボタン・タブ・表の欄）は、英語の 1.8 倍まで（漢字・ハングルは 1 字を 2 と数える）。越えると警告が出る。言語ごとの目安は、ラテン文字とロシア語で 10 字の英語に 18 字まで、ko・zh で 9 字まで。
- 入らないときは、表の語を縮めず、周りの語（冠詞・前置詞・動詞）を削る。それでも入らない語の短い形: pt_BR のライトレール = VLT、ru の内燃機関 = ДВС、ru の人件費指数 = индекс зарплат（これが短い形）。ほかは勝手に略さない。
- タブの名前（Expected speed、Town growth、Pollution and industry、Economy、Era & region、Statistics、Getting started）は 2 語までに収める。字「大」で並びが枠を超える言語は、Expected speed のタブだけ「速さ」の 1 語にする（de Geschwindigkeit、fr Vitesse、ru Скорость）。文の中とタブの中の見出しは「期待速度」のまま

### そのほか

- 使える字は、ゲームのフォントにある字だけ。U+2011（改行しないハイフン）は使わない。U+00A0（改行しない空白）はバニラの fr・es・pl が使っている。
- ru の「1900 г.」は、数と г. の間を U+00A0 にする（行末で年と г. が分かれるため）。nl の語の中のアポストロフィは、バニラと同じまっすぐな '。
- 刑や制裁に当たる語と、カードに当たる語は使わない（ペナルティ、セクションの訳を使う）。
- UI の「追加・設置」は、口語の「足す・置く」に当たる語（de draufpacken、es poner など）にしない。

## 4. 訳さない名前・時代紹介の歴史の用語

### そのまま残す

- MOD と略: Age of Mobility Rework、AoM、Public Roads、Speed Limit Tool、Industry Pollution Display、Industry Upgrades、Vehicle Emission Values、Industry Remover。窓の題の Age of Mobility（ja は「モビリティの時代」）も、訳さず Age of Mobility のまま
- 会社・人: Urban Games、Transport Fever 3、hummer、Stardorn、missionautopilot、Blacksteam、Kamil、camzu98、mod.io、GitHub
- ログと内部の名前: [AgeOfMobility]、stdout.txt、LOG_BOOK、emission_factors、company_growth_config、ticketPriceMultiplierAtMaxLevel、state
- 許諾と出典: MIT、CC0、CC BY 2.0、CC BY-SA 3.0、CC BY-SA 4.0、写真の撮影者・収蔵先・請求番号。「public domain」「Photo:」「cropped」は訳す
- 列車・船・会社の固有名: L’Obéissante、Mallard、GG1、Big Boy、Metroliner、Acela、Hikari、Nozomi、Heiwa、Tsubame、CarGoTram、Portram、Centram、Ideal X、Fairland、Warrior、TGV、ICE/V、300X、CVCC、EV1。ru・ko・zh はその文字での表記にし、初めて出る所にラテン文字を添えてよい。日本の列車の名前の意味（Peace など）は英語と同じ所に添える
- 単位: km、km/h、m、t、‰、dB、$。mph はそのまま（英語が併記する km/h も残す）。次の言語だけ、同じウィンドウに並ぶバニラの表示に合わせる（根拠の msgid: `{speed} km/h`・`{distance} km`・`{distance} m`・`{weight} t`）
  - ru: км/ч、км、м、т
  - nl: km/u（ほかは同じ）
  - zh_CN: 千米/时、千米、米、吨。kg は 千克、m³ は 立方米、mm・cm はそのまま。後ろの漢字との間は空けない（150 千米/时以上）。読み物（時代紹介・出来事）の年は「1981年」と空けない。例外: 速度のグラフの左上の単位（chart_unit）だけは、枠が狭いので km/h
  - ko: バニラの速さは「시속 {speed}킬로미터」で、数字の前にも語が付く。表や一覧に入らないので km/h のまま（数字との間は空ける: 85 km/h）。km・m・t はバニラと同じく空けない（120km）
- 地名・人名: その言語のふつうの表記。日本人の名前は英語と同じ「姓・名」の順。長音の記号（ō・ū）は付けない（英語と同じ。2026-12-24）

### 歴史の用語

いくつかの文にまたがって出るもの。根拠の W は Wikipedia の各言語版の記事の題と同じか、同じ語（2026-12-24 に見た）、WA は記事の題をもとに文に合わせて AoM が形を決めたもの（題の無い言語は AoM で決めた）、A は AoM で決めたもの。

| en | ja | 根拠 | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Shinkansen | 新幹線 | W | Shinkansen | Shinkansen | Shinkansen | Shinkansen | Shinkansen | Shinkansen | Shinkansen | Синкансэн | 신칸센 | 新干线 | 新幹線 |
| Chuo Shinkansen maglev | リニア中央新幹線 | W | Chuo-Shinkansen | Chuo Shinkansen | Chuo Shinkansen | Chuo Shinkansen | Chuo Shinkansen | Chuo Shinkansen | Chuo Shinkansen | Тюо-синкансэн | 주오 신칸센 | 中央新干线 | 中央新幹線 |
| maglev | リニア | W | Magnetschwebebahn | tren de levitación magnética | train à sustentation magnétique | treno a levitazione magnetica | magneetzweeftrein | kolej magnetyczna | maglev | маглев | 자기부상열차 | 磁悬浮列车 | 磁浮列車 |
| Japanese National Railways (JNR) | 国鉄 | WA | Japanische Staatsbahn (JNR) | Ferrocarriles Nacionales de Japón (JNR) | Chemins de fer nationaux du Japon (JNR) | Ferrovie Nazionali Giapponesi (JNR) | Japanse Staatsspoorwegen (JNR) | Japońskie Koleje Państwowe (JNR) | Ferrovias Nacionais do Japão (JNR) | Японские национальные железные дороги (JNR) | 일본국유철도(JNR) | 日本国有铁道（国铁） | 日本國有鐵道（國鐵） |
| Pollution Diet | 公害国会 | A | Umweltparlament | Parlamento contra la polución | Parlement contre la pollution | parlamento contro l'inquinamento | Vervuilingsparlement | sesja parlamentu o zanieczyszczeniach | Parlamento contra a Poluição | «Парламент о загрязнении» | 공해 국회 | 公害国会 | 公害國會 |
| four great pollution diseases | 四大公害病 | WA | vier grosse Umweltkrankheiten | cuatro grandes enfermedades por polución | quatre grandes maladies de la pollution | quattro grandi malattie da inquinamento | vier grote vervuilingsziekten | cztery wielkie choroby od zanieczyszczeń | quatro grandes doenças da poluição | четыре большие болезни от загрязнения | 4대 공해병 | 四大公害病 | 四大公害病 |
| Environment Agency (Japan) | 環境庁 | A | japanisches Umweltamt | Agencia de Medio Ambiente | Agence de l’environnement | Agenzia per l'ambiente | Milieuagentschap | Agencja Środowiska | Agência do Meio Ambiente | Агентство по охране окружающей среды Японии | 환경청 | 环境厅 | 環境廳 |
| Environmental Protection Agency (EPA) | 環境保護庁 | WA | Umweltschutzbehörde (EPA) | Agencia de Protección Ambiental (EPA) | Agence de protection de l’environnement (EPA) | Agenzia per la protezione dell'ambiente (EPA) | Environmental Protection Agency (EPA) | Agencja Ochrony Środowiska (EPA) | Agência de Proteção Ambiental (EPA) | Агентство по охране окружающей среды (EPA) | 환경보호청(EPA) | 环境保护局（EPA） | 環境保護署（EPA） |
| Clean Air Act（米） | 大気浄化法 | WA | Clean Air Act | Clean Air Act | Clean Air Act | Clean Air Act | Clean Air Act | Clean Air Act | Clean Air Act | Закон о чистом воздухе | 청정대기법 | 《清洁空气法》 | 《空氣清潔法》 |
| Muskie Act | マスキー法 | A | Muskie Act | Ley Muskie | loi Muskie | legge Muskie | Muskie Act | ustawa Muskiego | Lei Muskie | закон Маски | 머스키법 | 《马斯基法》 | 《馬斯基法》 |
| Interstate highways | 州間高速道路 | WA | Interstates | autopistas interestatales | autoroutes Interstate | autostrade Interstate | Interstates | autostrady międzystanowe | rodovias interestaduais | межштатные автомагистрали | 주간고속도로 | 州际公路 | 州際公路 |
| Great Smog of London | ロンドンの大スモッグ | WA | Londoner Smog-Katastrophe | Gran Niebla de Londres | Grand smog de Londres | Grande smog di Londra | Grote Smog van Londen | wielki smog londyński | Grande Nevoeiro de Londres | Великий смог | 런던 그레이트 스모그 | 伦敦烟雾事件 | 倫敦大煙霧 |
| Dieselgate | ディーゼルゲート | A | Dieselgate | Dieselgate | Dieselgate | Dieselgate | Dieselgate | Dieselgate | Dieselgate | «Дизельгейт» | 디젤게이트 | “柴油门” | 「柴油門」 |
| Berlin Airlift | ベルリン空輸 | A | Berliner Luftbrücke | puente aéreo de Berlín | pont aérien de Berlin | ponte aereo di Berlino | Berlijnse luchtbrug | berliński most powietrzny | ponte aérea de Berlim | берлинский воздушный мост | 베를린 공수 | 柏林空运 | 柏林空運 |
| Beeching Axe | ビーチングの斧 | WA | Beeching-Axt | el hacha de Beeching | la hache de Beeching | la scure di Beeching | de bijl van Beeching | siekiera Beechinga | o machado de Beeching | «топор Бичинга» | 비칭의 도끼 | “比钦大斧” | 「比欽大斧」 |
| Channel Tunnel | 英仏海峡トンネル | WA | Ärmelkanaltunnel | túnel del Canal de la Mancha | tunnel sous la Manche | tunnel della Manica | Kanaaltunnel | tunel pod kanałem La Manche | Túnel do Canal da Mancha | тоннель под Ла-Маншем | 채널 터널 | 英法海底隧道 | 英法海底隧道 |
| Yom Kippur War | 第四次中東戦争 | W | Jom-Kippur-Krieg | guerra de Yom Kipur | guerre du Kippour | guerra del Kippur | Jom Kipoeroorlog | wojna Jom Kipur | Guerra do Yom Kippur | Война Судного дня | 욤키푸르 전쟁 | 赎罪日战争 | 贖罪日戰爭 |
| oil crisis | 石油危機 | WA | Ölkrise | crisis del petróleo | choc pétrolier | crisi petrolifera | oliecrisis | kryzys naftowy | crise do petróleo | нефтяной кризис | 석유 파동 | 石油危机 | 石油危機 |
| Great Depression | 大恐慌 | W | Weltwirtschaftskrise | Gran Depresión | Grande Dépression | Grande depressione | Grote Depressie | wielki kryzys | Grande Depressão | Великая депрессия | 대공황 | 大萧条 | 經濟大蕭條 |
| Ford Model T | T型（フォード） | WA | Ford Modell T | Ford T | Ford T | Ford Model T | T-Ford | Ford Model T | Ford Modelo T | Ford Model T | 포드 모델 T | 福特T型车 | 福特T型車 |
| PCC car | PCCカー | WA | PCC-Wagen | tranvía PCC | tramway PCC | tram PCC | PCC-tram | tramwaj PCC | bonde PCC | трамвай PCC | PCC 전차 | PCC 电车 | PCC電車 |
| streetcar・trolley（北米） | 路面電車・トロリー | A | Strassenbahn | tranvía | tramway | tram | tram | tramwaj | bonde | трамвай | 노면전차 | 有轨电车 | 路面電車 |
| hovercraft | ホーバークラフト | W | Luftkissenboot | aerodeslizador | aéroglisseur | hovercraft | hovercraft | poduszkowiec | hovercraft | судно на воздушной подушке | 호버크래프트 | 气垫船 | 氣墊船 |
| Great East Japan Earthquake | 東日本大震災 | A | Grosses Ostjapanisches Erdbeben | Gran Terremoto del Este de Japón | grand séisme de l’Est du Japon | grande terremoto del Giappone orientale | Grote Oost-Japanse aardbeving | wielkie trzęsienie ziemi we wschodniej Japonii | Grande Terremoto do Leste do Japão | Великое восточнояпонское землетрясение | 동일본 대지진 | 东日本大地震 | 東日本大震災 |
| Great Kanto Earthquake | 関東大震災 | WA | Grosses Kanto-Erdbeben | Gran Terremoto de Kanto | grand séisme du Kanto | grande terremoto del Kanto | Grote Kanto-aardbeving | wielkie trzęsienie ziemi w Kanto | Grande Terremoto de Kanto | Великое землетрясение Канто | 간토 대지진 | 关东大地震 | 關東大地震 |
| 9-Euro-Ticket | 9ユーロチケット | A | 9-Euro-Ticket | 9-Euro-Ticket | 9-Euro-Ticket | 9-Euro-Ticket | 9-Euro-Ticket | 9-Euro-Ticket | 9-Euro-Ticket | 9-Euro-Ticket | 9유로 티켓 | 9欧元车票 | 9歐元車票 |
| charcoal bus | 木炭バス | A | Holzkohlebus | autobús de carbón vegetal | bus au charbon de bois | autobus a carbonella | houtskoolbus | autobus na węgiel drzewny | ônibus a carvão vegetal | автобус на древесном угле | 목탄 버스 | 木炭巴士 | 木炭公車 |
| third-sector railway | 第三セクターの鉄道 | A | Bahn des „dritten Sektors“ | ferrocarril del «tercer sector» | chemin de fer du « troisième secteur » | ferrovia del «terzo settore» | spoorlijn van de ‘derde sector’ | kolej „trzeciego sektora” | ferrovia de capital misto | железная дорога «третьего сектора» | "제3섹터" 철도 | “第三部门”铁路 | 「第三部門」鐵路 |
| broad gauge | 広軌 | A | Breitspur | vía ancha | voie large | scartamento largo | breedspoor | szeroki tor | bitola larga | широкая колея | 광궤 | 宽轨 | 寬軌 |
| standard gauge | 標準軌 | A | Normalspur | vía de ancho estándar | voie normale | scartamento normale | normaalspoor | tor normalny | bitola padrão | европейская колея | 표준궤 | 标准轨距 | 標準軌距 |
| route bus | 路線バス（BRT でない） | A | Linienbus | autobús de línea | bus de ligne | autobus di linea | lijnbus | zwykły autobus | ônibus comum | обычный автобус | 일반 버스 | 普通公交车 | 一般公車 |
| prefectural capital | 県庁所在地 | A | Präfekturhauptstadt | capital de la prefectura | chef-lieu de la préfecture | capoluogo della prefettura | hoofdstad van de prefectuur | stolica prefektury | capital da província | столица префектуры | 현청 소재지 | 县政府所在地 | 縣廳所在地 |
| earthquake recovery | 震災復興 | A | Wiederaufbau nach der Katastrophe | reconstrucción tras el desastre | reconstruction après la catastrophe | ricostruzione dopo il disastro | wederopbouw na de ramp | odbudowa po katastrofie | reconstrução após o desastre | восстановление после катастрофы | 재해 복구 | 灾后重建 | 災後重建 |

- 法律の名前は、zh では《》で囲む（ほかの法律も同じ）。
- third-sector railway は、日本の「自治体と民間がともに出資する会社」の鉄道。英語や各国語の「第 3 セクター」は非営利の団体の意味になるので、引用符を付け、初めて出る所に説明を添える（zh_CN なら「由地方政府与民间共同出资的公司经营」）。 説明の後の 2 回目からは、各国語の「第 3 セクター」を裸で書かず「この種の鉄道」と受ける。pt_BR は terceiro setor が非営利団体を指すので capital misto。
- Pollution Diet は日本の国会（Diet）。食事の diet に読めないよう、初めて出る所に「1970年の日本の国会」と分かる語を添える（一覧の文にはある）。
- Berlin Airlift: de は「Luftbrücke」だけでも通じる。時代紹介の題（ja「空の架け橋」）は Die Luftbrücke とし、Brücke am Himmel と直訳しない。
- ドイツの占領地区は de で Besatzungszone（amerikanische、sowjetische Besatzungszone など）。
- ディーゼル車の走行の禁止（2018年のハンブルク）は de で Dieselfahrverbot。Fahrverbot だけだと、免許の停止の刑や1973年の日曜の禁止とも読める。
- Emperor は人の名前を書かず「天皇」に当たる語（der Kaiser、el emperador、天皇 など）。

## 5. 本の題と引用（時代紹介・イベント）

訳し方の決まり:

- 引用の**原文の言語**に訳すときは、下の表の原文を使う（英語から訳し戻さない）。ほかの言語は、原文の意味から訳す。
- 状態が「未確認」のものは、原文を作らない。英語の文を普通に訳し、引用符は英語にある所だけに付ける。
- ボタン（button）は、引用をもとにした短い文が多い。引用そのものと書いていないものは、短い文として訳してよい。
- 「確認」は、発言の記録・本人の発表・その本や記事の写しで見たもの。「確認（二次）」は、それを引いたほかの本・記事・百科事典で見たもの。2026-12-24 に Web で見た。出典の URL は、時代紹介の下書き（`era_texts_draft.lua`）とイベントの下書きの sources。

### 引用

| 使う所 | 何の言葉か | 原文の言語 | 原文 | 状態 | 見た所・注意 |
|---|---|---|---|---|---|
| europe_1900 button・button_tip | 『フィガロ』1875年10月17日の言葉 | fr | « un break qui marchait tout seul » | 確認（二次） | Souvestre『Histoire de l’automobile』1907（archive.org）が引いた記事で確認。一覧の ja の説明にも原文がある |
| europe_1910 button・button_tip | タクシーの列を見たガリエニの言葉とされるもの | fr | « Eh bien, voilà au moins qui n’est pas banal ! » | 確認（二次） | Wikipedia 英語版 Joseph Gallieni。英語は Tuchman の本の訳。「とされる」を残す |
| europe_1910 background | “the war that will end war”（H. G. Wells） | en | The War That Will End War（1914年の本の題） | 確認（二次） | Wikipedia「War to end war」 |
| europe_1910 background | “a very simple idea”（ガリエニ） | fr | — | 未確認 | 原文が見つからない。英語から普通に訳し、直接の引用らしく作り込まない |
| europe_1910 background | “over by Christmas” | （通説の言い回し） | — | 未確認 | だれか 1 人の発言ではない。訳してよい |
| europe_1920 background | 『ラ・トリブーナ』紙の記者の言葉 | it | «Viaggio attraentissimo su un cemento liscio come un parquet» | 確認（二次） | Wikipedia イタリア語版 Autostrada dei Laghi |
| europe_1930 button・button_tip | 機関士ダディントンの言葉（BBC、1944年） | en | I gave Mallard her head and she just jumped to it like a live thing. | 確認（二次） | Lincolnshire Life の記事 |
| europe_1940 button・button_tip・background | エルンスト・ロイターの演説（1948年9月9日） | de | „… dass ihr diese Stadt und dieses Volk nicht preisgeben dürft und nicht preisgeben könnt!“ | 確認 | berlin.de の演説の全文（元のつづりは daß）。ボタンの英語はこの言葉をもとにした短い文で、引用そのものではない |
| europe_1950 button・button_tip | ビーバー委員会の報告（1954年11月） | en | a social and economic evil which should no longer be tolerated | 確認（二次） | Wembley の衛生報告 1954（Wellcome）に出る。そこでの引用符の有無は見ていない。ボタンは短くした文 |
| europe_1960 button・button_tip | ビーチングの言葉 | en | I suppose I’ll always be looked upon as the axe man, but it was surgery, not mad chopping. | 確認（二次） | Wikipedia 英語版 Richard Beeching（Hunter Davies の本が元） |
| europe_1960 background | “Britain’s most hated civil servant” | en | Britain’s most hated civil servant | 確認 | BBC News Magazine 2008-10-01 |
| europe_1970 button・button_tip | デン・ウイル首相の言葉 | nl | ‘Die tijd (van vóór de oliecrisis) komt nooit meer terug’ | 確認（二次） | DBNL の Ons Erfdeel 1980。括弧の中は記事の書き手の補い。よく引かれる形は Die tijd komt nooit meer terug |
| europe_1980 button・button_tip・background | ミッテラン大統領の演説（1981年9月22日） | fr | « Lyon est aujourd’hui à 2H40, et ne sera bientôt plus qu’à 2H de Paris. » | 確認 | elysee.fr の演説の全文。一覧の英語は少し整えた訳。fr は原文どおりの数字だと、つづりで書いた英語と合わず点検で落ちる（§3。deux heures quarante のようにつづりで書く） |
| europe_1990 button・button_tip | グレアム・ファッグの挨拶 | fr（英国人が言った） | Bonjour, mon ami | 確認 | Euronews 2019-05-05（Web Archive の写し）。どの言語でも訳さずこのまま |
| europe_1990 background | “the first man to cross the Channel by land for 8,000 years” | en | the first man to cross the Channel by land for 8000 years | 確認（二次） | Wikipedia 英語版 Channel Tunnel（BBC の解説者の言葉） |
| europe_2000 button・button_tip・background | カーゴトラムの車体の文字 | de | „Hier kommt elektrische Ladung“ | 確認（二次） | Wikipedia ドイツ語版 CarGoTram (Dresden)。de は原文のまま。ほかの言語は、原文を残して意味と掛け言葉の説明を添える |
| europe_2010 button・button_tip・background | マイケル・ホーンの言葉 | en | We have totally screwed up. | 確認 | The Truth About Cars 2015-09 |
| europe_2020 button・button_tip | ヴォルトマン VDV 会長の言葉 | de | „Wir werden trotzdem alles auf die Straßen und Schienen bringen was fahren kann“ | 確認 | VDV の発表 2022-05-31。de の文の中は ß を ss にそろえる（Strassen） |
| europe_2030 button・button_tip | ペルツォウスキーの言葉 | uk（英語の発表で確認） | For the first time in Ukraine’s modern history, a European-gauge railway has been built from scratch | 英文は確認、ウクライナ語は未確認 | EIB の発表 2025-322 |
| europe_2030 background | カミシンの言葉 | en（本人の投稿） | I must say, it was complicated. But we did it. | 確認 | 本人の 2023-02-21 の投稿（Fakty の記事）。一覧の英語も同じ |
| north_america_1900 button・button_tip | 『ニューヨーク・タイムズ』1904年10月28日 | en | It is hard to surprise New York permanently. | 確認 | 記事の写し（nycsubway.org）。記事の題は Our Subway Open: 150,000 Try It |
| north_america_1900 background | 同紙、日曜の見物客 | en | Out-of-Town Folks Made Picnic of It-- Brought Their Lunches.（1904年10月31日の見出し） | 確認 | nycsubway.org。英語の文法の崩れは原文のもの |
| north_america_1900 background | ハイラン市長の言葉 | en | My policy has been the preservation of democracy and the retention of the nickel fare. | 確認（二次） | Gotham Gazette |
| north_america_1910 button・button_tip | ヘンリー・フォード『My Life and Work』1922年 | en | The first step forward in assembly came when we began taking the work to the men instead of the men to the work. | 確認 | Project Gutenberg。ボタンは短くした文 |
| north_america_1920 button・button_tip | ボビー・トゥループの歌の一節 | en | Get your kicks on Route 66 | 歌の題は確認（Wikipedia）、歌詞は見ていない | 歌詞なので、どの言語でも英語のまま。歌の題も英語のまま |
| north_america_1920 background | スタインベック『怒りの葡萄』 | en | 66 is the mother road, the road of flight. | 確認 | 第 12 章の写し（ジョージタウン大学）。訳した本の決まった言い回しは見ていない |
| north_america_1920 background | “shortest, best and most scenic route” | en | shortest, best and most scenic route | 確認（二次） | Wikipedia 英語版 U.S. Route 66 |
| north_america_1930 background | “Old Rivets” | en | Old Rivets | 確認 | Living New Deal。あだ名なので英語のまま |
| north_america_1940 button・button_tip | 国防輸送局のポスター（1943年） | en | Is your trip necessary? Needless travel interferes with the War Effort | 確認 | FDR Library ほかの収蔵品の記録 |
| north_america_1950 button・button_tip・background | アイゼンハワー『At Ease』1967年 | en | The trip had been difficult, tiring and fun ／ … Germany had made me see the wisdom of broader ribbons across the land. | 確認（二次） | Wikipedia 英語版 Federal-Aid Highway Act of 1956 |
| north_america_1960 button・button_tip | ジョンソン大統領の演説（1965年9月30日） | en | an astronaut can orbit the earth faster than a man on the ground can get from New York to Washington | 確認 | American Presidency Project |
| north_america_1970 button・button_tip | ウォルト・ケリーのポスター（1970年） | en | We have met the enemy and he is us. | 確認（二次） | オハイオ州立大学の図書館。ポゴの言葉。英語を添えてよい |
| north_america_1990 button・button_tip | GM の EV1 の広告（1996年12月） | en | The electric car is… here. | 確認 | Digital Museums Canada の書き起こし |
| north_america_2000 title・button・button_tip | “Cash for Clunkers” | en | Cash for Clunkers | 確認（二次） | CARS 制度の通称。英語を残し、意味を添える |
| north_america_2010 button・button_tip | デルタ航空バスティアン CEO の言葉 | en | We will not pay those tariffs | 確認 | CNBC 2017-10-11 |
| north_america_2020 button・button_tip | バイデン大統領の演説（2021年11月15日） | en | America is moving again | 確認 | ホワイトハウスの記録 |
| north_america_2030 button・button_tip | クリス・アームソンの言葉 | en | The era of superhuman logistics has arrived | 確認 | Aurora の発表の写し（phoenixchamber.com、2026-02-26 の記事の本文に「“The era of superhuman logistics has arrived,” added Urmson.」） |
| north_america_2030 background | 同 | en | an honor of a lifetime | 確認 | Dallas Innovates 2025-05-01 |
| japan_1900 button・button_tip | 『東京朝日新聞』1906年3月2日の見出し | ja | 加藤外相独り国有に反対 | 確認（二次） | Wikipedia 日本語版 鉄道国有法（国会図書館の編年史を引く） |
| japan_1940 button・button_tip | 宮脇俊三『時刻表昭和史』 | ja | 日本の汽車は時刻表通りに走っていたのである | 確認（二次） | 乗りものニュース。一覧の英語の題「A Showa History in Timetables」は、出た英訳の題か分からない（未確認） |
| japan_1950 button・button_tip・background | ワトキンス調査団の報告書（1956年） | en | The roads of Japan are incredibly bad. No other industrial nation has so completely neglected its highway system. | 確認（二次） | 国土交通省 Roads in Japan 2021 |
| japan_1960 button・button_tip | 十河信二の言葉とされるもの | ja | これで新幹線はできたも同然！ | 確認（二次） | Wikipedia 日本語版。「とされる」を残す |
| japan_1960 background | 「世界の四バカ」 | ja | 世界の四バカ（乗りものニュースの題は「世界四バカ」） | 確認（二次） | 阿川弘之の記事そのものは未確認 |
| japan_1960 background | “Japan’s Bullet Train” | en | Japan’s Bullet Train | 確認（二次） | Wikipedia 日本語版 東海道新幹線。冊子の題なので英語のまま |
| japan_1970 button・button_tip | ホンダ 75年史 | ja | マスキー法への対応は企業本位の問題ではなく、自動車産業の社会的責任上なすべき義務である | 確認 | 本田技研工業の 75年史。ボタンは短くした文 |
| japan_1990 button・button_tip | 阿川弘之の言葉 | ja | 日本を代表する列車は大和言葉であるべき | 確認（二次） | 鉄道コム。伝えたのは阿川佐和子 |
| japan_2000 button・button_tip・background | 富山市の説明会での声 | ja | 路面電車はいつできるの？ | 確認 | 土木学会の記事（森市長の回想） |
| japan_2010 button・button_tip・background | 望月社長の方針 | ja | 動かせるところから動かす | 確認（二次） | NHK出版『新プロジェクトX』の試し読み |
| japan_2030 button・button_tip | JR東海の広告（品川駅前、2020年） | ja | そして、３大都市は、ひとつに。 | 確認 | 鉄道チャンネル（Web Archive の写し） |
| event_container button・button_tip | マルコム・マクリーンの言葉 | en | A ship earns money only when she’s at sea | 確認（二次） | Ebeling, Evolution of a Box, Invention & Technology。題も雑誌の名前も英語のまま |
| event_container title | The Box | en | The Box | （題） | ja も英語のまま。どの言語でも訳さない |
| event_pcc button・button_tip | トロント交通委員会の 1938年の言葉 | en | New cars! Fast, quiet, smooth—for TTC passengers. | 確認 | トロント市の展示。展示では「ポスター」でなく冊子（brochure）の表紙 |
| event_pcc background | コンウェイの言葉 | en | above all, its uncanny quietness of operation | 確認 | Canadian Rail No.569 |
| event_strawberries background | 1871年の園芸誌（The Horticulturist） | en | An hour’s difference in the arrival of a fruit train is sufficient to cause a decline in the price of 5 to 10 cents a quart upon all the fruit it carries. | 確認（二次） | Fletcher『The Strawberry in North America』1917（archive.org） |
| event_strawberries background | “Thunderbolt Express” | en | Thunderbolt Express | 確認（二次） | 同じ本。列車の名前なので英語のまま |

ボタンに原文の無いもの（AoM が書いた文。ふつうに訳す）: europe_1920、north_america_1930、north_america_1980、japan_1910、japan_1920、japan_1930、japan_1980、japan_2020、event_strawberries、event_super_express。

### 本・映画・新聞の題

| 題 | 原文の言語 | 使う所 | 訳した題 |
|---|---|---|---|
| The Guns of August（Barbara Tuchman、1962年） | en | europe_1910 button_tip | es Los cañones de agosto、it I cannoni d’agosto、nl De kanonnen van augustus、pl Sierpniowe salwy、pt_BR Os Canhões de Agosto、ru Августовские пушки（Wikipedia の著者の記事）。de の訳本は August 1914、fr は Août 14 だが、英語に無い数字が入って点検で落ちるので、英語の題のまま。zh_CN は《八月炮火》（上海译文出版社ほか。レビューで確認）。ko・zh_TW は訳本の題が未確認なので英語の題のまま |
| A Walk Along the Tracks（Hunter Davies、1982年） | en | europe_1960 button_tip | どの言語でも英語の題のまま |
| The Reshaping of British Railways（1963年の報告書） | en | europe_1960 | 英語の題のまま、意味を括弧で添えてよい |
| My Life and Work（Henry Ford、1922年） | en | north_america_1910 button_tip | de Mein Leben und Werk、es Mi vida y obra、it La mia vita e la mia opera、nl Mijn leven en werk、pl Moje życie i dzieło（Wikipedia の著者の記事）。ほかは未確認 → 英語の題のまま |
| The Grapes of Wrath（John Steinbeck、1939年） | en | north_america_1920 | de Früchte des Zorns、fr Les Raisins de la colère、it Furore、nl De druiven der gramschap、pl Grona gniewu、pt_BR As Vinhas da Ira、ru Гроздья гнева、ko 분노의 포도、zh_CN 愤怒的葡萄（Wikipedia の記事の題）。es Las uvas de la ira（同じ記事の本文。別の訳題もある）、zh_TW 憤怒的葡萄（記事の繁体字の表記） |
| (Get Your Kicks on) Route 66（Bobby Troup、1946年） | en | north_america_1920 | 歌の題。英語のまま |
| At Ease: Stories I Tell to Friends（Dwight D. Eisenhower、1967年） | en | north_america_1950 button_tip | 訳本の題は未確認 → 英語の題のまま |
| Who Killed the Electric Car?（映画、2006年） | en | north_america_1990 と題 | 記録映画の題。de Warum das Elektroauto sterben musste、fr Qui a tué la voiture électrique ?、it Chi ha ucciso l’auto elettrica?、ru Кто убил электромобиль?、ko 전기자동차를 누가 죽였나?、zh_CN 谁消灭了电动车（Wikipedia の記事の題）。es ¿Quién mató al coche eléctrico?、pt_BR Quem Matou o Carro Elétrico?。nl・pl は英語のまま。zh_TW は未確認で英語のまま。時代紹介の題は、この題の訳にそろえる |
| 時刻表昭和史（宮脇俊三） | ja | japan_1940 button_tip | 外国語の訳本は未確認。日本語の題をローマ字（Jikokuhyo Showa-shi）で書き、意味を括弧で添える。zh・ko は漢字・意味で |
| Le Figaro／La Tribuna／The New York Times／Time／The Guardian／東京朝日新聞（Tokyo Asahi Shimbun） | — | 各所 | 新聞・雑誌の名前。ラテン文字の言語は原語のまま。ru・ko・zh はその言語のふつうの表記（«Фигаро»、르 피가로、《费加罗报》など） |

## 6. 車両の名前（時代紹介の「新しく登場する車両」「販売終了」）

一覧の行の形は「1905: 名前 (bus, steam, 25 km/h, 6 passengers) — 注」。名前は、下の表のゲームの訳をそのまま使う（遊び手が車両ストアで見る名前と揃えるため）。

- 元: `mo` はバニラの base.mo、数字は Urban Games の公式 MOD（mod.io の id）の `strings.json`、「型抜き」は base.mo の「名前＋荷台の種類」から荷台の語を除いたもの、「固定」はどの言語でも同じ名前。
- **太字**は、ゲームの訳をそのまま使うと数字の点検で落ちるか、ゲームの訳がまちがっているので、変えたもの（nl・pl の Ten Wheeler は、公式 MOD の訳が Gondola = 無蓋貨車になっている）。

| en | 元 | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 2-6-0 Mogul | mo `VEHICLE_TRAIN_MOGUL_2_6_0_NAME` | Amerikanische 2-6-0 Mogul | 2-6-0 Mogul | 2-6-0 Mogul | 2-6-0 Mogul | 2-6-0 Mogul | 2-6-0 Mogul | 2-6-0 Mogul | 2-6-0 «Mogul» | 2-6-0 모굴 | 2-6-0“莫卧儿” | 2-6-0摩格爾 |
| 4-4-0 The General | `6413697:VEHICLE_TRAIN_GENERAL_NAME` | 4-4-0 The General | 4-4-0 The General | 4-4-0 The General | 4-4-0 The General | 4-4-0 The General | 4-4-0 The General | 4-4-0 The General | 4-4-0 «Генерал» | 4-4-0 더 제너럴 | 4-4-0 将军号 | 4-4-0 將軍號 |
| 4-4-2 Atlantic | mo `VEHICLE_TRAIN_ATLANTIC_4_4_2_NAME` | Amerikanische 4-4-2 Atlantic | 4-4-2 Atlantic | 4-4-2 Atlantic | 4-4-2 Atlantic | 4-4-2 Atlantic | 4-4-2 Atlantic | 4-4-2 Atlantic | 4-4-2 «Атлантик» | 4-4-2 아틀란틱 | 4-4-2 大西洋型 | 4-4-2大西洋 |
| A 3/5 | `6413687:VEHICLE_TRAIN_A3_5_705_NAME` | A 3/5 | A 3/5 | A 3/5 | A 3/5 | A 3/5 | A 3/5 | A 3/5 | A 3/5 | A 3/5 | A 3/5 | A 3/5 |
| ACF M-300 | mo `VEHICLE_TRAIN_M_300_NAME` | ACF M-300 | ACF M-300 | ACF M-300 | ACF M-300 | ACF M-300 | ACF M-300 | ACF M-300 | ACF M-300 | ACF M-300 | ACF M-300 | ACF M-300 |
| Ae 4/7 | `6435440:VEHICLE_TRAIN_AE_4_7_NAME` | Ae 4/7 | Ae 4/7 | Ae 4/7 | Ae 4/7 | Ae 4/7 | Ae 4/7 | Ae 4/7 | Ae 4/7 | Ae 4/7 | Ae 4/7 | Ae 4/7 |
| AEG Motor Car | mo `VEHICLE_TRAM_HALLE_NAME` | AEG Triebwagen | Coche motor AEG | Motrice AEG | Motrice AEG | AEG-motorwagen | Wagon silnikowy AEG | Bonde da AEG | Моторный вагон AEG | AEG 전동차 | AEG 动力车厢 | AEG動力電車 |
| AgustaWestland AW101 Merlin | mo `VEHICLE_HELICOPTER_AGUSTA_WESTLAND_AW101_NAME` | AgustaWestland AW101 Merlin | AgustaWestland AW101 Merlin | AgustaWestland AW101 Merlin | AgustaWestland AW101 Merlin | AgustaWestland AW101 Merlin | AgustaWestland AW101 Merlin | AW101 "Merlin" da AgustaWestland | AgustaWestland AW101 Merlin | 아구스타웨스트랜드 AW101 멀린 | 阿古斯塔·韦斯特兰 AW101 灰背隼 | 奧古斯塔偉士蘭AW101灰背隼 |
| Airbus A310 300F Freighter | mo `VEHICLE_PLANE_AIRBUS_A310_300F_NAME` | Airbus A310 300F Frachter | Airbus A310 300F Freighter | Avion-cargo Airbus A310 300F | Airbus A310 300F cargo | Airbus A310 300F (vracht) | Airbus A310 300F towarowy | A310 300F Freighter da Airbus | Грузовой Airbus A310 300F | 에어버스 A310 300F 화물기 | 空客 A310 300F 货机 | 空中巴士A310 300F運輸機 |
| Airbus A320 | mo `VEHICLE_PLANE_AIRBUS_A320_NAME` | Airbus A320 | Airbus A320 | Airbus A320 | Airbus A320 | Airbus A320 | Airbus A320 | A320 da Airbus | Airbus A320 | 에어버스 A320 | 空客A320 | 空中巴士A320 |
| Airbus Canada A220 | mo `VEHICLE_PLANE_BOMBARDIER_CS300_NAME` | Airbus Canada A220 | Airbus Canada A220 | Airbus Canada A220 | Airbus Canada A220 | Airbus Canada A220 | Airbus Canada A220 | Canada A220 da Airbus | Airbus Canada A220 | 에어버스 캐나다 A220 | 空客加拿大 220 | 空中巴士加拿大A220 |
| Airbus H225 Super Puma | mo `VEHICLE_HELICOPTER_AIRBUS_HELICOPTERS_H225_NAME` | Airbus H225 Super Puma | Airbus H225 Super Puma | Airbus H225 Super Puma | Airbus H225 Super Puma | Airbus H225 Super Puma | Airbus H225 Super Puma | H225 "Super Puma" da Airbus | Airbus H225 Super Puma | 에어버스 H225 슈퍼 푸마 | 空客 H225“超级美洲狮” | 空中巴士H225超級美洲豹 |
| ALCO 4-8-8-4 Big Boy | mo `VEHICLE_TRAIN_BIGBOY_NAME` | ALCO 4-8-8-4 Big Boy | ALCO 4-8-8-4 Big Boy | ALCO 4-8-8-4 Big Boy | ALCO 4-8-8-4 Big Boy | ALCO 4-8-8-4 Big Boy | ALCO 4-8-8-4 Big Boy | 4-8-8-4 "Big Boy" da ALCO | ALCO 4-8-8-4 «Большой мальчик» | ALCO 4-8-8-4 빅 보이 | ALCO 4-8-8-4“大男孩” | ALCO 4-8-8-4巨人號 |
| ALCO HH 600 | mo `VEHICLE_TRAIN_ALCO_HH600_NAME` | ALCO HH 600 | ALCO HH 600 | ALCO HH 600 | ALCO HH 600 | ALCO HH 600 | ALCO HH 600 | HH 600 da ALCO | ALCO HH 600 | ALCO HH 600 | ALCO HH 600 | ALCO HH 600 |
| American Horse-Drawn Carriage | `6413690:VEHICLE_TRUCK_HORSEWAGON_1850_USA_NAME` | Amerikanisches Pferdefuhrwerk | Coche de caballos estadounidense | Calèche américaine | Carrozza con i cavalli americana | Amerikaanse paardenkoets | Amerykański powóz konny | Carroça de Tração Animal Americana | Американская гужевая повозка | 미국 마차 | 美洲马拉卡车 | 美洲馬拉車 |
| AMO F-15 | mo `VEHICLE_TRUCK_AMO_F15_UNIV_NAME` | AMO F-15 | AMO F-15 | AMO F-15 | AMO F-15 | AMO F-15 | AMO F-15 | AMO F-15 | АМО-Ф-15 | AMO F-15 | AMO F-15 | AMO F-15 |
| AP1-88 Hovercraft | mo `VEHICLE_SHIP_HOVERCRAFT_AP1_88_NAME` | AP1-88 Hovercraft | Aerodeslizador AP1-88 | **Aéroglisseur AP1-88** | AP1-88 Hovercraft | AP1-88 Hovercraft | Poduszkowiec AP1-88 | Aerodeslizador AP1-88 | Судно на воздушной подушке AP1-88 | AP1-88 호버크래프트 | AP1-88 气垫船 | AP1-88氣墊船 |
| Articulated Cargo Tram | mo `VEHICLE_TRAM_F_TRAM_UNIV_NAME` | Gelenkgütertram | Tranvía articulado de cargamento | Tramway de fret articulé | Tram merci articolato | Gelede goederentram | Przegubowy tramwaj towarowy | Bonde de Carga Articulado | Сочлененный грузовой трамвай | 굴절 화물 전차 | 铰接式货运有轨电车 | 聯結式貨運輕軌 |
| Austrian Class 1042 | mo `VEHICLE_TRAIN_OBB_1042_NAME` | Reihe 1042 | Clase austriaca 1042 | Austrian Class 1042 | Austrian Class 1042 | 1042-serie | Austriacka klasa 1042 | Classe 1042 Austríaca | ÖBB 1042 | 오스트리아 1042형 | 奥地利 1042 型 | 奧地利1042型 |
| Avelia Liberty | mo `VEHICLE_TRAIN_AVELIA_LIBERTY_FRONT_NAME` | Avelia Liberty | Avelia Liberty | Avelia Liberty | Avelia Liberty | Avelia Liberty | Avelia Liberty | Avelia Liberty | Avelia Liberty | 아벨리아 리버티 | 阿维利亚自由号 | 阿維利亞自由號 |
| Baden Class VI c | mo `VEHICLE_TRAIN_BR75_4_NAME` | Badische VI c | Baden de clase VI c | Baden Class VI c | Baden Class VI c | Badische VI c | Badeńska klasa VI c | Classe VI c de Baden | Badische Class VI c | 바덴 VI c형 | 巴登 VI c 型 | 巴登VI c型 |
| Baltica | mo `VEHICLE_SHIP_BALTICA_NAME` | Baltica | Baltica | Baltica | Baltica | Baltica | Baltica | Baltica | «Балтика» | 발티카 | 波罗的海号 | 波羅的號 |
| Be 5/6 Cobra | `6435457:VEHICLE_TRAM_BE5_6_NAME` | Be 5/6 Cobra | Be 5/6 Cobra | Be 5/6 Cobra | Be 5/6 Cobra | Be 5/6 Cobra | Be 5/6 Cobra | Cobra Be 5/6 | Be 5/6 «Кобра» | Be 5/6 코브라 | Be 5/6 眼镜蛇 | Be 5/6 眼鏡蛇 |
| Beijing BK670 | mo `VEHICLE_BUS_BK_670_NAME` | Peking BK670 | BK670 de Pekín | Beijing BK670 | Beijing BK670 | Beijing BK670 | Beijing BK670 | BK670 de Pequim | BK670 (Китай) | 베이징 BK670 | 北京 BK670 | 北京BK670 |
| Bell 206 Long Ranger | mo `VEHICLE_HELICOPTER_BELL_206_L_LONG_RANGER_NAME` | Bell 206 Long Ranger | Bell 206 Long Ranger | Bell 206 Long Ranger | Bell 206 Long Ranger | Bell 206 Long Ranger | Bell 206 Long Ranger | Bell 206 Long Ranger | Bell 206 LongRanger | 벨 206 롱레인저 | 贝尔 206 长游骑兵 | 貝爾206長程遊騎兵 |
| Bell 47 | mo `VEHICLE_HELICOPTER_BELL_47_NAME` | Bell 47 | Bell 47 | Bell 47 | Bell 47 | Bell 47 | Bell 47 | Bell 47 | Bell 47 | 벨 47 | 贝尔 47 | 貝爾47 |
| Benz 3-Ton | 型抜き `VEHICLE_TRUCK_BENZ1912_BOX_NAME` | **Benz 3-Tonner** | Benz 3-Ton | Benz 3 tonnes | Benz 3-Ton | Benz 3-ton | Benz 3-Ton | Benz 3-Ton | Benz 3-Ton | 벤츠 3톤 | 奔驰 3 吨 | 賓士3噸 |
| Berkhof Duvedec | `6435435:VEHICLE_BUS_BERKHOF_DUVEDEC_NAME` | Berkhof Duvedec | Berkhof Duvedec | Berkhof Duvedec | Berkhof Duvedec | Berkhof Duvedec | Berkhof Duvedec | Berkhof Duvedec | Berkhof Duvedec | 벌코프 두브덱 | 贝尔考夫·杜德维克 | 貝爾考夫杜德維克 |
| Boeing 737-700 | mo `VEHICLE_PLANE_BOEING_737_700_NAME` | Boeing 737-700 | Boeing 737-700 | Boeing 737-700 | Boeing 737-700 | Boeing 737-700 | Boeing 737-700 | 737-700 da Boeing | Boeing 737-700 | 보잉 737-700 | 波音 737-700 | 波音737-700 |
| Boeing 737-700-C Freighter | mo `VEHICLE_PLANE_BOEING_737_700_CARGO_NAME` | Boeing 737-700-C Frachter | Boeing 737-700-C Freighter | Avion-cargo Boeing 737-700-C | Boeing 737-700-C cargo | Boeing 737-700-C (vracht) | Boeing 737-700-C towarowy | 737-700-C Freighter da Boeing | Грузовой Boeing 737-700-C | 보잉 737-700-C 화물기 | 波音 737-700-C 货机 | 波音737-700-C運輸機 |
| Boeing Vertol 234 Chinook | mo `VEHICLE_HELICOPTER_BOEING_VERTOL_234_CHINOOK_NAME` | Boeing Vertol 234 Chinook | Boeing Vertol 234 Chinook | Boeing Vertol 234 Chinook | Boeing Vertol 234 Chinook | Boeing Vertol 234 Chinook | Boeing Vertol 234 Chinook | Vertol 234 Chinook da Boeing | Boeing Vertol 234 Chinook | 보잉 베르톨 234 치누크 | 波音-伏托尔 234 “支奴干” | 波音維托爾234契努克 |
| Bombardier DHC-8 | mo `VEHICLE_PLANE_BOMBARDIER_Q400_NAME` | Bombardier DHC-8 | Bombardier DHC-8 | Bombardier DHC-8 | Bombardier DHC-8 | Bombardier DHC-8 | Bombardier DHC-8 | DHC-8 da Bombardier | Bombardier DHC-8 | 봄바디어 DHC-8 | 庞巴迪 DHC-8 | 龐巴迪DHC-8 |
| Bombardier DHC-8 Freighter | mo `VEHICLE_PLANE_BOMBARDIER_DHC_8_402PF_NAME` | Bombardier DHC-8 Frachter | Bombardier DHC-8 Freighter | Avion-cargo bombardier DHC-8 | Bombardier DHC-8 cargo | Bombardier DHC-8 (vracht) | Bombardier DHC-8 towarowy | DHC-8 Freighter da Bombardier | Грузовой Bombardier DHC-8 | 봄바디어 DHC-8 화물기 | 庞巴迪 DHC-8 货机 | 龐巴迪DHC-8運輸機 |
| Bombardier K4000 | mo `VEHICLE_TRAM_BOMBARDIER_K4000_NAME` | Bombardier K4000 | Bombardier K4000 | Bombardier K4000 | Bombardier K4000 | Bombardier K4000 | Bombardier K4000 | K4000 da Bombardier | Bombardier K4000 | 봄바디어 K4000 | 庞巴迪K4000 | 龐巴迪K4000 |
| Borealis | mo `VEHICLE_SHIP_KAKADUA_NAME` | Borealis | Borealis | Borealis | Borealis | Borealis | Borealis | Borealis | Borealis | 보레알리스 | 北极光号 | 北極光號 |
| Borsig | `6413687:VEHICLE_TRAIN_BORSIG_1860_NAME` | Borsig | Borsig | Borsig | Borsig | Borsig | Borsig | Borsig | Borsig | 보르지히 | 博斯希 | 博斯希 |
| BR 103.1 | `6435440:VEHICLE_TRAIN_BR_103_1_NAME` | BR 103.1 | BR 103.1 | BR 103.1 | BR 103.1 | BR 103.1 | BR 103.1 | BR 103.1 | BR 103.1 | BR 103.1 | BR 103.1 | BR 103.1 型 |
| BR 218 | `6435440:VEHICLE_TRAIN_BR_218_NAME` | BR 218 | BR 218 | BR 218 | BR 218 | BR 218 | BR 218 | BR 218 | BR 218 | BR 218 | BR 218 | BR 218 型 |
| BR 53 preuss. G 3 | `6413687:VEHICLE_TRAIN_BR53_PREUS_G3_NAME` | BR 53 preussisch G 3 | BR 53 preuss. G 3 | BR 53 preuss. G 3 | BR 53 preuss. G 3 | BR 53 preuss. G 3 | BR 53 preuss. G 3 | BR 53 preuss. G 3 | BR 53 preuss. G 3 | BR 53 프로이스. G 3 | BR 53 普鲁士 G 3 | BR 53 普魯士 G 3 型 |
| Br. Aerospace 146 | mo `VEHICLE_PLANE_BAE_146_NAME` | Br. Aerospace 146 | Br. Aerospace 146 | Br. Aerospace 146 | British Aerospace 146 | Br. Aerospace 146 | Br. Aerospace 146 | 146 da British Aerospace | Br. Aerospace 146 | BAe 146 | 英国宇航 BAe 146 | 英國航太146 |
| Br. Aerospace 146 Freighter | mo `VEHICLE_PLANE_BAE_146_CARGO_NAME` | Br. Aerospace 146 Frachter | Br. Aerospace 146 Freighter | Avion-cargo Br. Aerospace 146 | Br. Aerospace 146 cargo | Br. Aerospace 146 (vracht) | Br. Aerospace 146 towarowy | 146 Freighter da British Aerospace | Грузовой Br. Aerospace 146 | BAe 146 화물기 | 英国宇航 BAe 146 货机 | 英國航太146運輸機 |
| Bristol Type 170 Freighter | mo `VEHICLE_PLANE_BRISTOL_FREIGHTER_NAME` | Bristol Typ 170 Frachter | Bristol tipo 170 Freighter | Avion-cargo Bristol Type 170 | Bristol Type 170 cargo | Bristol Type 170 (vracht) | Bristol Type 170 towarowy | Type 170 Freighter da Bristol | Грузовой Bristol Type 170 | 브리스톨 타입 170 화물기 | 布里斯托尔 170 型货机 | 布里斯托170型運輸機 |
| British Class A4 | mo `VEHICLE_TRAIN_LNER_CLASS_A4_NAME` | Britische Klasse A4 | Clase británica A4 | British Class A4 | British Class A4 | Class A4 | Brytyjska klasa A4 | Classe A4 Britânica | LNER Class А4 | 영국 A4형 | 英国 A4 型 | 英國A4型 |
| CAF Urbos 3 | mo `VEHICLE_TRAM_CAF_URBOS3_NAME` | CAF Urbos 3 | CAF Urbos 3 | CAF Urbos 3 | CAF Urbos 3 | CAF Urbos 3 | CAF Urbos 3 | Urbos 3 da CAF | CAF Urbos 3 | CAF 우르보스 3 | CAF乌尔博斯3 | CAF Urbos 3 |
| Canadair CL-44 Freighter | mo `VEHICLE_PLANE_CANADAIR_CL_44_NAME` | Canadair CL-44 Frachter | Canadair CL-44 Freighter | Avion-cargo Canadair CL-44 | Canadair CL-44 cargo | Canadair CL-44 (vracht) | Canadair CL-44 towarowy | CL-44 Freighter da Canadair | Грузовой Canadair CL-44 | 캐나디어 CL-44 화물기 | 加拿大航空 CL-44 货机 | 加拿大航空工業CL-44運輸機 |
| Canadian Trawler | mo `VEHICLE_SHIP_BRITISH_COLUMBIA_NAME` | Kanadischer Kutter | Arrastrero canadiense | Chalutier canadien | Battello da pesca canadese | Canadese trawler | Kanadyjski trawler | Barco Canadense | Канадский траулер | 캐나다 트롤선 | 加拿大拖网渔船 | 加拿大式拖網船 |
| Cap Arkona | mo `VEHICLE_SHIP_CAP_ARKONA_NAME` | Cap Arkona | Cap Arkona | Cap Arkona | Cap Arkona | Cap Arkona | Cap Arkona | Cap Arcona | «Кап Аркона» | 캡 아르코나 | 卡普·阿尔科纳号 | 阿科納角號 |
| Ce 2/2 SchSt | `6435457:VEHICLE_TRAM_SCHST_NAME` | Ce 2/2 SchSt | Ce 2/2 SchSt | Ce 2/2 SchSt | Ce 2/2 SchSt | Ce 2/2 SchSt | Ce 2/2 SchSt | Ce 2/2 SchSt | Ce 2/2 SchSt | Ce 2/2 SchSt | Ce 2/2 SchSt | Ce 2/2 SchSt |
| Ce 6/8 II Crocodile | mo `VEHICLE_TRAIN_C6_8_NAME` | Ce 6/8 II Krokodil | Ce 6/8 II Crocodile | Ce 6/8 II Crocodile | Coccodrillo Ce 6/8 II | Ce 6/8 II Krokodil | Ce 6/8 II Krokodyl | Ce 6/8 II "Crocodilo" | Ce 6/8 II «Крокодил» | Ce 6/8 II Crocodile | Ce 6/8 II “鳄鱼” | Ce 6/8 II鱷魚 |
| Changchun 3000 | mo `VEHICLE_TRAM_CHANGCHUN3000_NAME` | Changchun 3000 | Changchun 3000 | Changchun 3000 | Changchun 3000 | Changchun 3000 | Changchun 3000 | Changchun 3000 | Changchun 3000 | 창춘 3000 | 长春3000 | 長春3000 |
| Chevrolet C60 | `6435463:VEHICLE_BUS_CHEVROLET_C60_1974_NAME` | Chevrolet C60 | Chevrolet C60 | Chevrolet C60 | Chevrolet C60 | Chevrolet C60 | Chevrolet C60 | Chevrolet C60 | Chevrolet C60 | 쉐보레 C60 | 雪佛兰C60 | 雪佛蘭 C60 |
| China Railways SS9G | `6435423:VEHICLE_TRAIN_CHINA_SS9G_NAME` | China Railways SS9G | China Railways SS9G | China Railways SS9G | China Railways SS9G | China Railways SS9G | China Railways SS9G | China Railways SS9G | SS9G | 중국고속철도 SS9G | 韶山9G型 | 中國鐵路韶山 9 型 |
| Chinese Class DF4B | mo `VEHICLE_TRAIN_CHINA_DF4B_NAME` | Chinesische Baureihe DF4B | Clase china DF4B | Chinese Class DF4B | Chinese Class DF4B | China Railways DF4B | Chińska klasa DF4B | Classe DF4B Chinesa | DF4B (Китай) | 중국 DF4B형 | 中国 DF4B 型 | 中國鐵路DF4B型 |
| Chinese Class DF5 | mo `VEHICLE_TRAIN_CHINA_DF5_NAME` | Chinesische Baureihe DF5 | Clase china DF5 | Chinese Class DF5 | Chinese Class DF5 | China Railways DF5 | Chińska klasa DF5 | Classe DF5 Chinesa | DF5 (Китай) | 중국 DF5형 | 中国 DF5 型 | 中國鐵路DF5型 |
| Chinese Class HXD3B | mo `VEHICLE_TRAIN_CHINA_HXD3B_NAME` | Chinesische Baureihe HXD3B | Clase china HXD3B | Chinese Class HXD3B | Chinese Class HXD3B | China Railways HXD3B | Chińska klasa HXD3B | Classe HXD3B Chinesa | HXD3B (Китай) | 중국 HXD3B형 | 中国 HXD3B 型 | 中國鐵路HXD3B型 |
| Chinese Class JF1 | mo `VEHICLE_TRAIN_CHINA_JF1_NAME` | Chinesische Baureihe JF1 | Clase china JF1 | Chinese Class JF1 | Chinese Class JF1 | China Railways JF1 | Chińska klasa JF1 | Classe JF1 Chinesa | JF1 (Китай) | 중국 JF1형 | 中国 JF1 型 | 中國鐵路JF1型 |
| Chinese Class RM | mo `VEHICLE_TRAIN_CHINA_RM_NAME` | Chinesische Baureihe RM | Clase china RM | Chinese Class RM | Chinese Class RM | China Railways RM | Chińska klasa RM | Classe RM Chinesa | RM (Китай) | 중국 RM형 | 中国 RM 型 | 中國鐵路RM型 |
| Chinese Class SS4G | mo `VEHICLE_TRAIN_SHAOSHAN_4G_NAME` | Chinesische Baureihe SS4G | Clase china SS4G | Chinese Class SS4G | Chinese Class SS4G | China Railways SS4G | Chińska klasa SS4G | SS4G da China Railways | China Railways SS4G | 사오산 SS4G | 中国SS4G型 | 中國鐵路SS4G |
| Citroën U55 Cityrama | mo `VEHICLE_BUS_CITROEN_CITYRAMA_NAME` | Citroën U55 Cityrama | Citroën U55 Cityrama | Citroën U55 Cityrama | Citroën U55 Cityrama | Citroën U55 Cityrama | Citroën U55 Cityrama | U55 Cityrama da Citroën | Citroën U55 Cityrama | 시트로엥 U55 시티라마 | 雪铁龙 U55 城市观光巴士 | 雪鐵龍U55城市全景 |
| CLe 2/4 Roter Pfeil | mo `VEHICLE_TRAIN_ROTERPFEIL_NAME` | CLe 2/4 Roter Pfeil | CLe 2/4 Roter Pfeil | CLe 2/4 Roter Pfeil | CLe 2/4 Roter Pfeil | CLe 2/4 Roter Pfeil | CLe 2/4 Roter Pfeil | CLe 2/4 Roter Pfeil | CLe 2/4 Roter Pfeil | CLe 2/4 Roter Pfeil | CLe 2/4红箭 | CLe 2/4紅箭 |
| Convair CV 990 Coronado | mo `VEHICLE_PLANE_CONVAIR_CV_990_NAME` | Convair CV 990 Coronado | Convair CV 990 Coronado | Convair CV 990 Coronado | Convair CV 990 Coronado | Convair CV 990 Coronado | Convair CV 990 Coronado | CV 990 Coronado da Convair | Convair CV 990 Coronado | 컨베어 CV 990 코로나도 | 康维尔 CV-990 “科罗纳多” | 康維爾CV 990科羅納多 |
| Curtiss C-46 Commando | mo `VEHICLE_PLANE_CURTISS_C46_COMMANDO_NAME` | Curtiss C-46 Commando | Curtiss C-46 Commando | Curtiss C-46 Commando | Curtiss C-46 Commando | Curtiss C-46 Commando | Curtiss C-46 Commando | C-46 Commando da Curtiss | Curtiss C-46 «Коммандо» | 커티스 C-46 코만도 | 寇蒂斯 C-46 “突击队员” | 柯蒂斯C-46突擊隊員 |
| D 1/3 | `6413687:VEHICLE_TRAIN_D1_3_NEW_NAME` | D 1/3 | D 1/3 | D 1/3 | D 1/3 | D 1/3 | D 1/3 | D 1/3 | D 1/3 | D 1/3 | D 1/3 | D 1/3 型 |
| Daimler Deck Seat Car | mo `VEHICLE_BUS_ABOAG_NAME` | Daimler Decksitzwagen | Coche con asientos de cubierta Daimler | Daimler Deck Seat Car | Autobus a due piani scoperto Daimler | Omnibus van Daimler | Omnibus Daimler | Carro com Assentos Elevados Daimler | Кресельный автобус Daimler | 다임러 데크 시트 카 | 戴姆勒敞篷座椅车 | 戴姆勒雙層座巴士 |
| Damen Fast Ferry | mo `VEHICLE_SHIP_DAMEN_FERRY_NAME` | Damen Schnellfähre | Damen Fast Ferry | Damen Fast Ferry | Damen Fast Ferry | Damen Fast Ferry | Szybki prom Damen | Balsa Rápida da Damen | Damen Fast Ferry | 다멘 고속 페리호 | 达门高速渡轮 | 達門高速渡輪 |
| Damen Tanker 800 | mo `VEHICLE_SHIP_DAMEN_TANKER_NAME` | Damen Tanker 800 | Damen Tanker 800 | Damen Tanker 800 | Damen Tanker 800 | Damen Tanker 800 | Damen Tanker 800 | Tanker 800 da Damen | Damen Tanker 800 | 다멘 탱커 800 | 达门油轮800型 | 達門800型油輪 |
| De Havilland DH.106 Comet | mo `VEHICLE_PLANE_DE_HAVILLAND_COMET_4B_NAME` | De Havilland DH.106 Comet | De Havilland DH.106 Comet | De Havilland DH.106 Comet | De Havilland DH.106 Comet | De Havilland DH.106 Comet | De Havilland DH.106 Comet | DH.106 Comet da De Havilland | De Havilland DH.106 Comet | 드 하빌랜드 DH.106 코멧 | 德哈维兰 DH.106“彗星” | 德哈維蘭DH.106彗星 |
| DL 3000 Witt | `6435457:VEHICLE_TRAM_DL_3000_WITT_NAME` | DL 3000 Witt | DL 3000 Witt | DL 3000 Witt | DL 3000 Witt | DL 3000 Witt | DL 3000 Witt | DL 3000 Witt | DL 3000 Witt | DL 3000 위트 | DL3000 | DL 3000 威特 |
| DMG Cannstatt | `6413690:VEHICLE_TRUCK_DMG_CANNSTATT_NAME` | DMG Cannstatt | DMG Cannstatt | DMG Cannstatt | DMG Cannstatt | DMG Cannstatt | DMG Cannstatt | DMG Cannstatt | DMG Cannstatt | DMG 칸슈타트 | DMG康斯塔特 | DMG 康斯塔特 |
| Douglas DC-3 | mo `VEHICLE_PLANE_DOUGLAS_DC3_NAME` | Douglas DC-3 | Douglas DC-3 | Douglas DC-3 | Douglas DC-3 | Douglas DC-3 | Douglas DC-3 | DC-3 da Douglas | Douglas DC-3 | 더글라스 DC-3 | 道格拉斯 DC-3 | 道格拉斯DC-3 |
| Douglas DC-4 | mo `VEHICLE_PLANE_DOUGLAS_DC4_NAME` | Douglas DC-4 | Douglas DC-4 | Douglas DC-4 | Douglas DC-4 | Douglas DC-4 | Douglas DC-4 | DC-4 da Douglas | Douglas DC-4 | 더글라스 DC-4 | 道格拉斯 DC-4 | 道格拉斯DC-4 |
| Dresden CarGoTram | mo `VEHICLE_TRAM_CAR_GO_TRAM_NAME` | Dresden CarGoTram | CarGoTram de Dresde | Dresden CarGoTram | Dresden CarGoTram | CarGoTram | Drezdeński CarGoTram | CarGoTram de Dresden | CarGoTram (Дрезден) | 드레스덴 카고트램 | 德累斯顿 CarGoTram | 德勒斯登CarGoTram |
| Droshky | mo `VEHICLE_BUS_DROSHKY_NAME` | Droschke | Droshky | Droschky | Droshky | Drosjki | Dorożka | Droshky | Дрожки | 드로쉬키 | 德罗什基马车 | 敞篷四輪馬車 |
| DUEWAG Motor Car | mo `VEHICLE_TRAM_DUEWAG_TW_NAME` | DUEWAG Grossraumtriebwagen | Coche motor DUEWAG | Motrice DUEWAG | Motrice DUEWAG | DUEWAG-motorwagen | Wagon silnikowy DUEWAG | Bonde da DUEWAG | Моторный вагон DUEWAG | 뒤바크 전동차 | DUEWAG 动力车厢 | 杜瓦格動力電車 |
| DUEWAG Typ N8C | mo `VEHICLE_TRAM_DUEWAG_N8C_NAME` | DUEWAG Typ N8C | DUEWAG tipo N8C | DUEWAG Typ N8C | DUEWAG Typ N8C | DUEWAG Typ N8C | DUEWAG Typ N8C | Typ N8C da DUEWAG | DUEWAG Typ N8C | 뒤바크 타입 N8C | DUEWAG N8C 型 | 杜瓦格N8C型 |
| Dunara Castle | mo `VEHICLE_SHIP_DUNARA_CASTLE_NAME` | Dunara Castle | Dunara Castle | Dunara Castle | Dunara Castle | Dunara Castle | Dunara Castle | Dunara Castle | «Замок Дунара» | 두나라 캐슬 | 邓纳拉城堡号 | 杜娜拉堡號 |
| Dux | `6435410:VEHICLE_BUS_DUX_NAME` | Dux | Dux | Dux | Dux | Dux | Dux | Dux | Dux | 덕스 | 杜克斯 | 杜克斯 |
| EMD AEM-7 | mo `VEHICLE_TRAIN_EMD_AEM_7_NAME` | EMD AEM-7 | EMD AEM-7 | EMD AEM-7 | EMD AEM-7 | EMD AEM-7 | EMD AEM-7 | AEM-7 da EMD | EMD AEM-7 | EMD AEM-7 | EMD AEM-7 | EMD AEM-7 |
| EMD F A-Unit | mo `VEHICLE_TRAIN_EMD_FA_NAME` | EMD F A-Unit | Unidad A de EMD F | EMD F A-Unit | EMD F unità A | EMD F A-Unit | EMD F A-Unit | Unidade A da EMD F | EMD F A-Unit | EMD F A-Unit | EMD F A-型 | EMD F A-Unit |
| EMD SD40-2 | mo `VEHICLE_TRAIN_EMD_SD40_NAME` | EMD SD40-2 | EMD SD40-2 | EMD SD40-2 | EMD SD40-2 | EMD SD40-2 | EMD SD40-2 | SD40-2 da EMD | EMD SD40-2 | EMD SD40-2 | EMD SD40-2 | EMD SD40-2 |
| ES1 Lastochka | mo `VEHICLE_TRAIN_ES1_LASTOCHKA_FRONT_NAME` | ES1 Lastochka | ES1 Lastochka | ES1 Lastochka | ES1 Lastochka | ES1 Lastosjka | ES1 Łastoczka | ES1 Lastochka | ЭС1 «Ласточка» | ES1 라스타치카 | ES1“燕子” | ES1燕子號 |
| Eurocopter 120B Colibri | mo `VEHICLE_HELICOPTER_EC120B_COLIBRI_NAME` | Eurocopter 120B Colibri | Eurocopter 120B Colibri | Eurocopter 120B Colibri | Eurocopter 120B Colibri | Eurocopter 120B Colibri | Eurocopter 120B Colibri | Eurocopter 120B Colibri | Eurocopter 120B Colibri | 유로콥터 120B 콜리브리 | **欧洲直升机 120B“蜂鸟”** | 歐洲直升機120B蜂鳥 |
| European Horse-Drawn Carriage | `6413690:VEHICLE_TRUCK_HORSEWAGON_1850_NAME` | Europäisches Pferdefuhrwerk | Coche de caballos europeo | Calèche européenne | Carrozza con i cavalli europea | Europese paardenkoets | Europejski powóz konny | Carroça de Tração Animal Europeia | Европейская гужевая повозка | 유럽 마차 | 欧洲马拉卡车 | 歐洲馬拉車 |
| FAW Jiefang J6P | mo `VEHICLE_TRUCK_FAW_JIEFANG_J6P_UNIV_NAME` | FAW Jiefang J6P | FAW Jiefang J6P | FAW Jiefang J6P | FAW Jiefang J6P | FAW Jiefang J6P | FAW Jiefang J6P | Jiefang J6P da FAW | FAW Jiefang J6P | FAW 지에팡 J6P | 一汽解放 J6P | FAW解放J6P |
| Fokker 100 | mo `VEHICLE_PLANE_FOKKER_100_NAME` | Fokker 100 | Fokker 100 | Fokker 100 | Fokker 100 | Fokker 100 | Fokker 100 | Fokker 100 | Fokker 100 | 포커 100 | 福克 100 | 福克100 |
| Fokker F VII A | mo `VEHICLE_PLANE_FOKKER_F_VII_A_NAME` | Fokker F VII A | Fokker F VII A | Fokker F VII A | Fokker F VII A | Fokker F VII A | Fokker F VII A | Fokker F.VII | Fokker F VII A | 포커 F VII A | 福克 F VII A | 福克F VII A |
| Ford Model 77 | 型抜き `VEHICLE_TRUCK_FORD_77_BULK_NAME` | Ford Model 77 | Ford Model 77 | Ford Model 77 | Ford Modello 77 | Ford Model 77 | Ford Model 77 | Model 77 da Ford | **Ford Model 77** | 포드 모델 77 | 福特 77 | 福特77型 |
| Ford Model AA | 型抜き `VEHICLE_TRUCK_FORD_AA_BOX_NAME` | Ford Model AA | Ford Model AA | Ford Model AA | Ford Modello AA | Ford Model AA | Ford Model AA | Model AA da Ford | Ford Model AA | 포드 모델 AA | 福特 Model AA | 福特AA型 |
| Freightliner FLD 112 | 型抜き `VEHICLE_TRUCK_FREIGHTLINER_FLD_112_BOX_NAME` | Freightliner FLD 112 | Freightliner FLD 112 | Freightliner FLD 112 | Freightliner FLD 112 | Freightliner FLD 112 | Freightliner FLD 112 | FLD 112 da Freightliner | Freightliner FLD 112 | 프라이트라이너 FLD 112 | 福莱纳 FLD 112 | 福萊納FLD 112 |
| Fuxing Hao | mo `VEHICLE_TRAIN_FUXING_HAO_FRONT_NAME` | Fuxing Hao | Fuxing Hao | Fuxing Hao | Fuxing Hao | Fuxing Hao | Fuxing Hao | Fuxing Hao | Fuxing Hao | 푸싱 하오 | 复兴号 | 復興號 |
| Gaggenau C40 | `6435410:VEHICLE_BUS_GAGGENAU_C40_NAME` | Gaggenau C40 | Gaggenau C40 | Gaggenau C40 | Gaggenau C40 | Gaggenau C40 | Gaggenau C40 | Gaggenau C40 | Gaggenau C40 | 가그나우 C40 | 嘉格纳C40 | 嘉格納 C40 |
| GAZ 3307 | mo `VEHICLE_TRUCK_GAZ_3307_UNIV_NAME` | GAZ-3307 | GAZ 3307 | GAZ 3307 | GAZ 3307 | GAZ 3307 | GAZ 3307 | 3307 da GAZ | ГАЗ-3307 | 가즈 3307 | 嘎斯 3307 | GAZ 3307 |
| GAZ MM | 型抜き `VEHICLE_TRUCK_GAZ_MM_STAKE_NAME` | GAZ-MM | GAZ MM | GAZ MM | GAZ MM | GAZ MM | GAZ MM | MM da GAZ | ГАЗ-ММ | 가즈 MM | 嘎斯 MM | GAZ MM |
| Gaz MM Flatbed Truck | `6435460:VEHICLE_TRUCK_GAZ_MM_UNIVERSAL_NAME` | GAZ-MM Pritschen-Lkw | Camión de caja abierta Gaz MM | Camion à plateau Gaz MM | Gaz MM a base piatta | Gaz MM dieplader | Półciężarówka Gaz MM | Caminhão de Grade Baixa GAZ MM | ГАЗ-ММ безбортовой | Gaz MM 평상형 트럭 | Gaz MM平板卡车 | Gaz MM 平板貨車 |
| GE 25-ton Switcher | mo `VEHICLE_TRAM_GE_25_TON_SW_NAME` | GE 25t-Rangierlok | Locomotora de maniobras GE 25-ton | GE 25-ton Switcher | Locomotiva da manovra GE 25-ton | GE 25-ton rangeerlocomotief | 25-tonowa lokomotywa manewrowa GE | 25-ton Switcher da GE | GE 25-ton Switcher | GE 25톤 스위처 | GE 25 吨调车机车 | GE 25噸調車機車 |
| GE P42DC | mo `VEHICLE_TRAIN_GE_P42_DC_NAME` | GE P42DC | GE P42DC | GE P42DC | GE P42DC | GE P42 DC | GE P42DC | P42DC da GE | GE P42DC | GE P42DC | GE P42DC | GE P42DC |
| German Class 185 | mo `VEHICLE_TRAIN_BR_185_TRAXX_NAME` | Baureihe 185 | Clase alemana 185 | German Class 185 | German Class 185 | BR 185 | Niemiecka klasa 185 | Classe 185 Alemã | DR-Baureihe 185 | 독일 185형 | 德国 185 型 | 德國185型 |
| German Class 246 | mo `VEHICLE_TRAIN_BR_246_TRAXX_NAME` | Baureihe 246 | Clase alemana 246 | German Class 246 | German Class 246 | BR 246 | Niemiecka klasa 246 | Classe 246 Alemã | DB-Baureihe 246 | 독일 246형 | 德国 246 型 | 德國246型 |
| German Class E 94 | mo `VEHICLE_TRAIN_BR_E94_NAME` | Baureihe E 94 | Clase alemana E 94 | German Class E 94 | German Class E 94 | BR E 94 | Niemiecka klasa E 94 | Classe E 94 Alemã | DR-Baureihe E 94 | 독일 E 94형 | 德国 E94 型 | 德國E 94型 |
| German Class V 100 | mo `VEHICLE_TRAIN_DB_V100_NAME` | Baureihe V 100 | Clase alemana V 100 | German Class V 100 | German Class V 100 | BR V 100 | Niemiecka klasa V 100 | Classe V 100 Alemã | DR-Baureihe V 100 | 독일 V 100형 | 德国 V100 型 | 德國V 100型 |
| GHL Oita Hovercraft | mo `VEHICLE_SHIP_OITA_HOVERCRAFT_NAME` | GHL Oita Hovercraft | GHL Oita Hovercraft | Aéroglisseur GHL Oita | GHL Oita Hovercraft | GHL Oita Hovercraft | Poduszkowiec GHL Oita | Aerodeslizador GHL Oita | Судно на воздушной подушке GHL Oita | GHL 오이타 호버크래프트 | GHL大分气垫船 | GHL大分氣墊船 |
| GM New Look Fishbowl | mo `VEHICLE_BUS_GM_FISHBOWL_NAME` | GM New Look Fishbowl | GM New Look Fishbowl | GM New Look Fishbowl | GM New Look Fishbowl | GM New Look Fishbowl | GM New Look Fishbowl | "Fishbowl" da GM | GM New Loo «Аквариум» | GM 뉴 룩 피쉬보울 | 通用汽车New Look“鱼缸” | GM New Look金魚缸 |
| GMC 660 DFM | mo `VEHICLE_TRUCK_GMC_660_DFM_UNIV_NAME` | GMC 660 DFM | GMC 660 DFM | GMC 660 DFM | GMC 660 DFM | GMC 660 DFM | GMC 660 DFM | 660 DFM da GM | GMC 660 DFM | GMC 660 DFM | GMC 660 DFM | GMC 660 DFM |
| Gotha T1 Motor Car | mo `VEHICLE_TRAM_TYP1_NAME` | Gotha T1 Triebwagen | Coche motor Gotha T1 | Motrice Gotha T1 | Motrice Gotha T1 | Gotha T1-motorwagen | Wagon silnikowy Gotha T1 | Bonde T1 da Gotha | Моторный вагон Gotha T1 | 고타 T1 전동차 | 哥达 T1 动力车厢 | 哥塔T1動力電車 |
| HADAG Type 2000 | mo `VEHICLE_SHIP_HADAG_TYPE_2000_NAME` | HADAG Typ 2000 | HADAG tipo 2000 | HADAG Type 2000 | HADAG Type 2000 | HADAG Type 2000 | HADAG Type 2000 | Type 2000 da HADAG | HADAG Typ 2000 | 하다그 타입 2000 | HADAG 2000型 | HADAG 2000型 |
| Hercules XI Towboat | mo `VEHICLE_SHIP_HERKULES_XI_UNIVERSAL_NAME` | Herkules XI Schubboot | Remolcador Hercules XI | Hercules XI Towboat | Spintore Hercules XI | Hercules XI (duwboot) | Holownik Hercules XI | Rebocador Hercules XI | Буксир Hercules XI | 허큘리스 XI 예인선 | 赫拉克勒斯XI型拖船 | 赫拉克勒斯XI拖船 |
| Horse Carriage | mo `VEHICLE_TRUCK_HORSE_CART_MEDIUM_NAME` | Pferdefuhrwerk | Carruaje de caballos | Chariot hippomobile | Carro a cavalli | Paardenkoets | Wóz konny | Carroça Puxada por Cavalos | Конная повозка | 말마차 | 马车 | 馬車 |
| Horse Carriage with Barrels | mo `VEHICLE_TRUCK_HORSE_CART_BARRELS_NAME` | Pferdefuhrwerk mit Fässern | Carruaje tirado por caballos con barriles | Chariot hippomobile avec tonneaux | Carro a cavalli con barili | Paardenkoets met tonnen | Wóz konny z beczkami | Carroça Puxada por Cavalos com Barris | Конная повозка с бочками | 통을 실은 말마차 | 载桶马车 | 桶裝貨物馬車 |
| Horse Tram | mo `VEHICLE_TRAM_DOUBLE_HORSE_NAME` | Pferdetram | Tranvía de caballos | Tramway hippomobile | Tram a cavalli | Paardentram | Tramwaj konny | Bonde Puxado por Cavalos | Конка | 말 전차 | 马拉有轨电车 | 輕軌馬車 |
| Horse-drawn Carriage | `6413690:VEHICLE_BUS_HORSE_CARRIAGE_NAME` | Pferdekutsche | Coche de caballos | Calèche | Carrozza con i cavalli | Postkoets | Powóz z końmi | Carroça de tração animal | Гужевая повозка | 마차 | 马拉车厢 | 馬車 |
| Horse-Drawn Streetcar | `6413701:VEHICLE_TRAM_STRASSENBAHN1850_NAME` | Pferdebahn | Tranvía de caballos | Tramway hippomobile | Tram trainato da cavalli | Paardentram | Tramwaj konny | Bonde de Tração Animal | Конка | 객마차 | 有轨马车 | 有軌馬車 |
| Horse-Drawn Streetcar USA | `6413701:VEHICLE_TRAM_HORSE_TROLLEY_CAR_NAME` | Pferdetram USA | Tranvía de caballos estadounidense | Tramway hippomobile des États-Unis | Tram trainato da cavalli USA | Paardentram VS | Tramwaj konny w USA | Bonde de Tração Animal dos EUA | Конка США | 객마차 USA | 美国有轨马车 | 美國有軌馬車 |
| ICE 1 | mo `VEHICLE_TRAIN_ICE1_FRONT_NAME` | ICE 1 | ICE 1 | ICE 1 | ICE 1 | ICE 1 | ICE 1 | ICE 1 | ICE 1 | 아이스 1 | ICE 1 | ICE 1 |
| Inter-City 125 | mo `VEHICLE_TRAIN_HST_125_FRONT_NAME` | Inter-City 125 | Inter-City 125 | Inter-City 125 | Inter-City 125 | Inter-City 125 | Inter-City 125 | InterCity 125 | Inter-City 125 | 인터시티 125 | 城际125 | 城際125 |
| Irisbus Crossway LE | mo `VEHICLE_BUS_IRISBUS_CROSSWAY_LE_NAME` | Irisbus Crossway LE | Irisbus Crossway LE | Irisbus Crossway LE | Irisbus Crossway LE | Irisbus Crossway LE | Irisbus Crossway LE | Crossway LE da Irisbus | Irisbus Crossway LE | 아이리스버스 크로스웨이 저상 | 伊瑞斯巴士 Crossway LE | 伊薩客車Crossway LE |
| Isuzu BU10P | mo `VEHICLE_BUS_ISUZU_BU10P_NAME` | Isuzu BU10P | Isuzu BU10P | Isuzu BU10P | Isuzu BU10P | Isuzu BU10P | Isuzu BU10P | BU10P da Isuzu | Isuzu BU10P | 이스즈 BU10P | 五十铃 BU10P | 五十鈴BU10P |
| Isuzu Elf TLD20 | mo `VEHICLE_TRUCK_ISUZU_ELF_TLD20_UNIV_NAME` | Isuzu Elf TLD20 | Isuzu Elf TLD20 | Isuzu Elf TLD20 | Isuzu Elf TLD20 | Isuzu Elf TLD20 | Isuzu Elf TLD20 | Elf TLD20 da Isuzu | Isuzu Elf TLD20 | 이스즈 엘프 TLD20 | 五十铃 Elf TLD20 | 五十鈴Elf TLD20 |
| Italian Class ETR 450 | mo `VEHICLE_TRAIN_ETR_450_FRONT_NAME` | Italienischer ETR 450 | Clase italiana ETR 450 | Italian Class ETR 450 | Italian Class ETR 450 | ETR 450 | Włoska klasa ETR 450 | Classe ETR 450 Italiana | ETR 450 (Италия) | 이탈리아 ETR 450형 | 意大利 ETR 450 型 | 義大利ETR 450型 |
| Ivan | `6413701:VEHICLE_TRAM_IVAN_NAME` | Ivan | Ivan | Ivan | Ivan | Ivan | Ivan | Ivan | «Иван» | 이반 | 伊万 | 伊凡 |
| Japanese Class EF66 | mo `VEHICLE_TRAIN_JR_EF66_100_NAME` | Japanische Klasse EF66 | Clase japonesa EF66 | Japanese Class EF66 | Japanese Class EF66 | JR-klasse EF66 | Japońska klasa EF66 | Classe EF66 Japonesa | EF66 (Япония) | 일본 EF66형 | 日本 EF66 型 | 日本EF66型 |
| Junkers F 13 Herta | mo `VEHICLE_PLANE_JUNKERS_F_13_NAME` | Junkers F 13 Herta | Junkers F 13 Herta | Junkers F 13 Herta | Junkers F 13 Herta | Junkers F 13 Herta | Junkers F 13 Herta | F 13 Herta da Junkers | Junkers F-13 Herta | 융커스 F 13 헤르타 | 容克斯F13 “赫尔塔” | 容克斯F 13赫塔 |
| Junkers JU-52 Iron Annie | mo `VEHICLE_PLANE_JUNKERS_JU_52_NAME` | Junkers JU-52 Tante Ju | Junkers JU-52 Iron Annie | Junkers JU-52 Iron Annie | Junkers JU-52 Iron Annie | Junkers JU-52 Iron Annie | Junkers JU-52 „Żelazna Anka” | JU-52 "Iron Annie" da Junkers | Junkers Ju-52 «Тетушка Ю» | 융커스 JU-52 아이언 애니 | 容克斯 JU-52“铁安妮” | 容克斯JU-52鋼鐵安妮 |
| Kaman K-MAX | mo `VEHICLE_HELICOPTER_KAMAN_K_MAX_NAME` | Kaman K-MAX | Kaman K-MAX | Kaman K-MAX | Kaman K-MAX | Kaman K-MAX | Kaman K-MAX | K-MAX da Kaman | Kaman K-MAX | 카만 K-MAX | 卡曼 K-MAX | 卡曼K-MAX |
| Kenworth K100E | 型抜き `VEHICLE_TRUCK_KENWORTH_K100E_BOX_NAME` | Kenworth K100E | Kenworth K100E | Kenworth K100E | Kenworth K100E | Kenworth K100E | Kenworth K100E | K100E da Kenworth | Kenworth K100E | 켄워스 K100E | 肯沃斯 K100E | 肯沃斯K100E |
| King Long Merry Combo | mo `VEHICLE_BUS_KING_LONG_NAME` | King Long Merry Combo | King Long Merry Combo | King Long Merry Combo | King Long Merry Combo | King Long Merry Combo | King Long Merry Combo | Merry Combo da King Long | King Long Merry Combo | 킹롱 메리 콤보 | 金龙陆地公务舱 | 金龍Merry Combo |
| KTM 1 | `6435457:VEHICLE_TRAM_KTM_1_NAME` | KTM 1 | KTM 1 | KTM 1 | KTM 1 | KTM 1 | KTM 1 | KTM 1 | КТМ-1 | KTM 1 | KTM 1 | KTM 1 |
| L'Obéissante | mo `VEHICLE_BUS_OBEISSANTE_NAME` | L'Obéissante | L'Obéissante | L’Obéissante | L'Obéissante | L'Obéissante | L'Obéissante | L'Obéissante | L'Obéissante | 로베이상트 | “顺从者号” | L'Obéissante |
| Landauer | `6413690:VEHICLE_BUS_LANDAUER_NAME` | Landauer | Landauer | Landauer | Landauer | Landauer | Landauer | Landauer | Landauer | 란다우어 | 兰道尔 | 蘭道爾 |
| LM 68 | `6435457:VEHICLE_TRAM_LM_68_NAME` | LM 68 | LM 68 | LM 68 | LM 68 | LM 68 | LM 68 | LM 68 | ЛМ-68 | LM 68 | LM 68 | LM 68 |
| Lockheed L-100 Hercules | mo `VEHICLE_PLANE_HERCULES_L100_NAME` | Lockheed L-100 Hercules | Lockheed L-100 Hercules | Lockheed L-100 Hercules | Lockheed L-100 Hercules | Lockheed L-100 Hercules | Lockheed L-100 Hercules | L-100 Hercules da Lockheed | Lockheed L-100 Hercules | 록히드 L-100 허큘리스 | 洛克希德 L-100“大力神” | 洛克希德L-100赫拉克勒斯 |
| Lockheed L-1049 Super Connie | mo `VEHICLE_PLANE_SUPER_CONNIE_NAME` | Lockheed L-1049 Super Connie | Lockheed L-1049 Super Connie | Lockheed L-1049 Super Connie | Lockheed L-1049 Super connie | Lockheed L-1049 Super Connie | Lockheed L-1049 „Super Connie” | L-1049 Super Connie da Lockheed | Lockheed L-1049 Super Connie | 록히드 L-1049 슈퍼 코니 | 洛克希德 L-1049 “超级星座”。 | 洛克希德L-1049超級康尼 |
| Lockheed L-1049D/H Super Connie | mo `VEHICLE_PLANE_SUPER_CONNIE_CARGO_NAME` | Lockheed L-1049D/H Super Connie | Lockheed L-1049D/H Super Connie | Lockheed L-1049D/H Super Connie | Lockheed L-1049D/H Super connie | Lockheed L-1049D/H Super Connie | Lockheed L-1049D/H „Super Connie” | L-1049D/H Super Connie da Lockheed | Lockheed L-1049D/H Super Connie | 록히드 L-1049D/H 슈퍼 코니 | 洛克希德 L-1049D/H“超级星座” | 洛克希德L-1049D/H超級康尼 |
| Luise Deymann | mo `VEHICLE_SHIP_LUISE_DEYMANN_NAME` | Luise Deymann | Luise Deymann | Luise Deymann | Luise Deymann | Luise Deymann | Luise Deymann | Luise Deymann | Luise Deymann | 루이제 데이먼 | 路易丝·戴曼号 | 路易絲戴曼號 |
| Mack | `6435463:VEHICLE_BUS_MACK_1900_USA_NAME` | Mack | Mack | Mack | Mack | Mack | Mack | Mack | Mack | 맥 | 麦克公交 | 麥克公車 |
| Mack AC | 型抜き `VEHICLE_TRUCK_MACK_AC_STAKE_NAME` | Mack AC | Mack AC | Mack AC | Mack AC | Mack AC | Mack AC | AC da Mack | Mack AC | 맥 AC | 马克 AC | 麥克AC |
| MAN 19.304 | mo `VEHICLE_TRUCK_MAN_19_304_UNIV_NAME` | MAN 19.304 | MAN 19.304 | MAN 19.304 | MAN 19.304 | MAN 19.304 | MAN 19.304 | 19.304 da MAN | MAN 19.304 | 맨 19.304 | 曼恩 19.304 | MAN 19.304 |
| MAN SL 192 | `6435435:VEHICLE_BUS_MAN_SL_192_NAME` | MAN SL 192 | MAN SL 192 | MAN SL 192 | MAN SL 192 | MAN SL 192 | MAN SL 192 | MAN SL 192 | MAN SL 192 | MAN SL 192 | MAN SL192 | 德曼 SL 192 |
| Maz 103 | `6435410:VEHICLE_BUS_MAZ_103_NAME` | Maz 103 | Maz 103 | Maz 103 | Maz 103 | Maz 103 | Maz 103 | Maz 103 | МАЗ-103 | 마즈 103 | Maz 103 | 小 103 |
| McDonnell Douglas DC-10-30 | mo `VEHICLE_PLANE_DOUGLAS_DC10_30_NAME` | McDonnell Douglas DC-10-30 | McDonnell Douglas DC-10-30 | McDonnell Douglas DC-10-30 | McDonnell Douglas DC-10-30 | McDonnell Douglas DC-10-30 | McDonnell Douglas DC-10-30 | DC-10-30 da McDonnell Douglas | McDonnell Douglas DC-10-30 | 맥도넬 더글라스 DC-10-30 | 麦克唐纳·道格拉斯 DC-10-30 | 麥克唐納-道格拉斯DC-10-30 |
| McDonnell Douglas DC-10-30CF | mo `VEHICLE_PLANE_DOUGLAS_DC10_30_CF_NAME` | McDonnell Douglas DC-10-30CF | McDonnell Douglas DC-10-30CF | McDonnell Douglas DC-10-30CF | McDonnell Douglas DC-10-30CF | McDonnell Douglas DC-10-30CF | McDonnell Douglas DC-10-30CF | DC-10-30CF da McDonnell Douglas | McDonnell Douglas DC-10-30CF | 맥도넬 더글라스 DC-10-30CF | 麦克唐纳·道格拉斯 DC-10-30CF | 麥克唐納-道格拉斯DC-10-30CF |
| Mercedes-Benz Citaro G1 | mo `VEHICLE_BUS_MB_CITARO_G1_NAME` | Mercedes-Benz Citaro G1 | Mercedes-Benz Citaro G1 | Mercedes-Benz Citaro G1 | Mercedes-Benz Citaro G1 | Mercedes-Benz Citaro G1 | Mercedes-Benz Citaro G1 | Citaro G1 da Mercedes-Benz | Mercedes-Benz Citaro G1 | 메르세데스-벤츠 시타로 G1 | 梅赛德斯-奔驰 Citaro G1 | 賓士eCitaro G1 |
| Mercedes-Benz eCitaro | mo `VEHICLE_BUS_ECITARO_NAME` | Mercedes-Benz eCitaro | Mercedes-Benz eCitaro | Mercedes-Benz eCitaro | Mercedes-Benz eCitaro | Mercedes-Benz eCitaro | Mercedes-Benz eCitaro | Citaro Elétrico da Mercedes-Benz | Mercedes-Benz eCitaro | 메르세데스-벤츠 e시타로 | 梅赛德斯-奔驰 eCitaro | 賓士eCitaro |
| Mercedes-Benz O 6600 | `6435435:VEHICLE_BUS_BENZ_O6600_NAME` | Mercedes-Benz O 6600 | Mercedes-Benz O 6600 | Mercedes-Benz O 6600 | Mercedes-Benz O 6600 | Mercedes-Benz O 6600 | Mercedes-Benz O 6600 | Mercedes-Benz O 6600 | Mercedes-Benz O 6600 | 메르세데스 벤츠 O 6600 | 梅赛德斯-奔驰 O 6600 | 梅賽德斯-賓士 O 6600 |
| Mercedes-Benz O303 | mo `VEHICLE_BUS_MB_O303_NAME` | Mercedes-Benz O303 | Mercedes-Benz O303 | Mercedes-Benz O303 | Mercedes-Benz O303 | Mercedes-Benz O303 | Mercedes-Benz O303 | O303 da Mercedes-Benz | Mercedes-Benz O303 | 메르세데스-벤츠 O303 | 梅赛德斯-奔驰 O303 | 賓士O303 |
| Mercedes-Benz O405 G | mo `VEHICLE_BUS_MB_O405G_NAME` | Mercedes-Benz O405 G | Mercedes-Benz O405 G | Mercedes-Benz O405 G | Mercedes-Benz O405 G | Mercedes-Benz O405 G | Mercedes-Benz O405 G | O405 G da Mercedes-Benz | Mercedes-Benz O405 G | 메르세데스-벤츠 O405 G | 梅赛德斯-奔驰 O405 G | 賓士O405 G |
| Mercedes-Benz Urban eTruck | mo `VEHICLE_TRUCK_URBAN_ETRUCK_NAME` | Mercedes-Benz Urban eTruck | Mercedes-Benz Urban eTruck | Mercedes-Benz Urban eTruck | Mercedes-Benz Urban eTruck | Mercedes-Benz Urban eTruck | Mercedes-Benz Urban eTruck | Urban eTruck da Mercedes-Benz | Mercedes-Benz Urban eTruck | 메르세데스-벤츠 어반 e트럭 | 梅赛德斯-奔驰 Urban eTruck | 賓士Urban eTruck |
| Meridian Ferry | mo `VEHICLE_SHIP_HONG_KONG_FERRY_BOAT_NAME` | Meridian-Fähre | Ferri Meridian | Meridian Ferry | Meridian Ferry | Meridian (veerboot) | Prom Meridian | Balsa da Meridian | Паром Meridian | 메리디안 페리호 | 午星渡轮 | 子午線渡輪 |
| Metroliner | mo `VEHICLE_TRAIN_METROLINER_NAME` | Metroliner | Metroliner | Metroliner | Metroliner | Metroliner | Metroliner | Metroliner | Metroliner | 메트로라이너 | 都会特快 | 都市快線 |
| Mil Mi-26TC | mo `VEHICLE_HELICOPTER_MIL_MI26TC_NAME` | Mil Mi-26TC | Mil Mi-26TC | Mil Mi-26TC | Mil Mi-26TC | Mil Mi-26TC | Mil Mi-26TC | Mil Mi-26TC | Ми-26TC | 밀 Mi-26TC | 米尔 Mi-26TC | Mil Mi-26TC |
| Milano Series 4000 | mo `VEHICLE_TRAM_ATM_4000_NAME` | Milano Serie 4000 | Serie Milano 4000 | Milano Series 4000 | Milano Series 4000 | ATM 4000 | Milano Series 4000 | Série 4000 de Milão | ATM serie 4000 (Милан) | 밀라노 시리즈 4000 | 米兰 4000 系列 | 米蘭4000系 |
| Mitsubishi Fuso B46 | mo `VEHICLE_BUS_FUSO_B46_NAME` | Mitsubishi Fuso B46 | Mitsubishi Fuso B46 | Mitsubishi Fuso B46 | Mitsubishi Fuso B46 | Mitsubishi Fuso B46 | Mitsubishi Fuso B46 | Fuso B46 da Mitsubishi | Mitsubishi Fuso B46 | 미쓰비시 후소 B46 | 三菱扶桑 B46 | 三菱扶桑B46 |
| Moscow Vityaz M | mo `VEHICLE_TRAM_VITYAZ_M_NAME` | Moskau Witjas M | Vityaz M de Moscú | Moscow Vityaz M | Moscow Vityaz M | Vityaz M | Moskiewski Witiaź M | Vityaz M de Moscou | Витязь-М (Москва) | 모스크바 비탸지 M | 莫斯科维季亚兹 M 型 | 莫斯科Vityaz M |
| MS Diamant | mo `VEHICLE_SHIP_MS_DIAMANT_NAME` | MS Diamant | MS Diamant | MS Diamant | MS Diamant | MS Diamant | MS Diamant | MS Diamant | MS Diamant | MS 디아망 | MS 钻石号 | MS鑽石號 |
| MS Stadt Kiel | mo `VEHICLE_SHIP_MS_STADT_KIEL_NAME` | MS Stadt Kiel | MS Stadt Kiel | MS Stadt Kiel | MS Stadt Kiel | MS Stadt Kiel | MS Stadt Kiel | MS Stadt Kiel | MS Stadt Kiel | MS 슈타트 킬 | MS 基尔城号 | MS基爾市號 |
| New Flyer D40 | mo `VEHICLE_BUS_D40_NAME` | New Flyer D40 | New Flyer D40 | New Flyer D40 | New Flyer D40 | New Flyer D40 | New Flyer D40 | D40 da New Flyer | New Flyer D40 | 뉴 플라이어 D40 | New Flyer D40 | 紐福來D40 |
| NextGen VTOL | mo `VEHICLE_HELICOPTER_LEONARDO_AW609_NAME` | NextGen Senkrechtstarter | NextGen VTOL | NextGen VTOL | NextGen VTOL | NextGen VTOL | NextGen VTOL | VTOL NextGen | NextGen VTOL | 넥스트젠 VTOL | NextGen VTOL | 次世代VTOL |
| NoHAB AA16 | `6435440:VEHICLE_TRAIN_NOHAB_NAME` | NoHAB AA16 | NoHAB AA16 | NoHAB AA16 | NoHAB AA16 | NoHAB AA16 | NoHAB AA16 | NoHAB AA16 | NoHAB AA16 | NoHAB AA16 | NoHAB AA16 | NoHAB AA16 型 |
| Norwegian Class El 18 | mo `VEHICLE_TRAIN_EL_18_NAME` | Norwegische El 18 | Clase noruega El 18 | Norwegian Class El 18 | Norwegian Class El 18 | El 18 | Norweska klasa El 18 | Classe El 18 Norueguesa | NSB El 18 | 노르웨이 El 18형 | 挪威 EI 18 型 | 挪威El 18型 |
| Nuremberg F Motor Car | mo `VEHICLE_TRAM_MOSCOW_F_NAME` | Nürnberg F Triebwagen | Coche motor Nuremberg F | Motrice F de Nuremberg | Motrice Nuremberg F | Nürnberg F-motorwagen | Wagon silnikowy Nuremberg F | Bonde Nuremberg F | Серия Ф — Моторный вагон | 뉘른베르크 F 전동차 | 纽伦堡F型内燃机电车 | 紐倫堡F動力車 |
| NW First Truck | `6413690:VEHICLE_TRUCK_NW_FIRST_TRUCK_NAME` | NW First Truck | NW First Truck | NW First Truck | NW First Truck | NW First Truck | NW First Truck | NW First Truck | NW First Truck | NW 퍼스트 트럭 | NW 第一卡车 | NW 第一貨車 |
| Pennsylvanian Class GG1 | mo `VEHICLE_TRAIN_CLASS_PRR_GG1_NAME` | Pennsylvanische Klasse GG1 | Clase pensilvana GG1 | Pennsylvanian Class GG1 | Pennsylvanian Class GG1 | PRR-klasse GG1 | Pensylwańska klasa GG1 | Classe GG1 da Pensilvânia | Pennsylvania Railroad Class GG1 | 펜실베이니아 GG1형 | 宾夕法尼亚 GG1 型 | 賓夕法尼亞GG1型 |
| Piasecki H-21 Workhorse | mo `VEHICLE_HELICOPTER_PIASECKI_H21_NAME` | Piasecki H-21 Workhorse | Piasecki H-21 Workhorse | Piasecki H-21 Workhorse | Piasecki H-21 Workhorse | Piasecki H-21 Workhorse | Piasecki H-21 Workhorse | H-21 Workhorse da Piasecki | Piasecki H-21 Workhorse | 피아세키 H-21 워크호스 | 皮亚塞茨基 H-21“驮马” | 皮亞塞基H-21工作馬 |
| Pittsburgh PCC 1643 | mo `VEHICLE_TRAM_PCC_1643_PITTSBURGH_NAME` | Pittsburgh PCC 1643 | PCC 1643 de Pittsburgh | Pittsburgh PCC 1643 | Pittsburgh PCC 1643 | PCC 1643 | Pittsburgh PCC 1643 | PCC 1643 de Pittsburgh | PCC 1643 (Питтсбург) | 피츠버그 PCC 1643 | 匹兹堡 PCC1643 | 匹茲堡PCC 1643 |
| PLM 220 | `6413687:VEHICLE_TRAIN_PLM_220_NAME` | PLM 220 | PLM 220 | PLM 220 | PLM 220 | PLM 220 | PLM 220 | PLM 220 | PLM 220 | PLM 220 | PLM 220 | PLM 220 型 |
| Postbus ET 13 | mo `VEHICLE_BUS_ET13_NAME` | Postbus ET 13 | Postbus ET 13 | Postbus ET 13 | Postbus ET 13 | Postbus ET 13 | Postbus ET 13 | ET 13 da Postbus | Сельский автобус ET 13 | 우편 버스 ET 13 | 奥地利邮政 ET 13 | 郵政巴士ET 13 |
| Prussian Class T 3 | mo `VEHICLE_TRAIN_BR89_NAME` | Preussische T 3 | Prussian de clase T 3 | Prussian Class T 3 | Prussian Class T 3 | Pruisische T 3 | Pruska klasa T 3 | Classe T 3 Prussiana | Preußische T 3 | 프로이센 T 3형 | 普鲁士 T3 型 | 普魯士T 3型 |
| PS Trillium | mo `VEHICLE_SHIP_PS_TRILLIUM_NAME` | PS Trillium | PS Trillium | PS Trillium | PS Trillium | PS Trillium | PS Trillium | PS Trillium | PS Trillium | PS 트릴리움 | PS 翠莉恩号 | PS延齡草號 |
| RABe 502 Twindexx | mo `VEHICLE_TRAIN_TWINDEXX_FRONT_NAME` | RABe 502 Twindexx | RABe 502 Twindexx | RABe 502 Twindexx | RABe 502 Twindexx | RABe 502 Twindexx | RABe 502 Twindexx | RABe 502 Twindexx | RABe 502 Twindexx | RABe 502 트윈덱스 | RABe 502 双层列车 | RABe 502 Twindexx |
| Rampini Eltron | mo `VEHICLE_BUS_RAMPINI_2025_NAME` | Rampini Eltron | Rampini Eltron | Rampini Eltron | Rampini Eltron | Rampini Eltron | Rampini Eltron | Eltron da Rampini | Rampini Eltron | 람피니 엘트론 | 兰皮尼 Eltron | Rampini Eltron |
| Rivian EDV | 型抜き `VEHICLE_TRUCK_RIVIAN_EDV_NAME` | Rivian EDV | Rivian EDV | Rivian EDV | Rivian EDV | Rivian EDV | Rivian EDV | EDV da Rivian | Rivian EDV | 리비안 EDV | Rivian EDV | 里維安EDV |
| Russian Class B | `6413684:VEHICLE_TRAIN_RUSSIAN_CLASS_B_NAME` | Russian Class B | Clase B rusa | Classe B russe | Russian Class B | Russian Class B | Rosyjska klasa B | Classe B Russa | Паровоз В | 러시안 클래스 B | 俄罗斯帝国B型 | 俄羅斯 B 型 |
| Russian Class CHS4 | `6435423:VEHICLE_TRAIN_RUSSIAN_CLASS_CHS4_NAME` | Russian Class CHS4 | Clase CHS4 rusa | Classe CHS4 russe | Russian Class CHS4 | Russian Class CHS4 | Rosyjska klasa CHS4 | Classe CHS4 Russa | ЧС4 | 러시안 클래스 CHS4 | 苏联CHS4型 | 俄羅斯 CHS4 型 |
| Russian Class F Fairlie | `6413684:VEHICLE_TRAIN_RUSSIAN_CLASS_F_FAIRLIE_NAME` | Russian Class F Fairlie | Clase F Fairlie rusa | Classe F Fairlie russe | Russian Class F Fairlie | Russian Class F Fairlie | Rosyjska klasa F Fairlie | Classe F Fairlie Russa | Паровоз Ф (Ферли) | 러시안 클래스 F 페어린 | 俄罗斯帝国F型费尔利式 | 俄羅斯 F 型費爾利式 |
| Russian Class FD | `6435430:VEHICLE_TRAIN_RUSSIAN_CLASS_FD_NAME` | Russian Class FD | Clase FD rusa | Classe FD russe | Russian Class FD | Russian Class FD | Rosyjska klasa FD | Classe FD Russa | Паровоз ФД | 러시안 클래스 FD | 苏联FD型 | 俄羅斯 FD 型 |
| Russian Class GV | `6413684:VEHICLE_TRAIN_RUSSIAN_CLASS_GV_NAME` | Russian Class GV | Clase GV rusa | Classe GV russe | Russian Class GV | Russian Class GV | Rosyjska klasa GV | Classe GV Russa | Паровоз ГВ | 러시안 클래스 GV | 俄罗斯帝国G型 | 俄羅斯 GV 型 |
| Russian Class OB | mo `VEHICLE_TRAIN_RUSSIAN_CLASS_OB_NAME` | Russische Baureihe OB | Clase rusa OB | Russian Class OB | Russian Class OB | Russische klasse OB | Rosyjska klasa OB | Classe OB Russa | ОВ | 러시아 OB형 | 俄罗斯 OB 型 | 俄羅斯OB型 |
| Russian Class P36 | `6435430:VEHICLE_TRAIN_RUSSIAN_CLASS_P36_NAME` | Russian Class P36 | Clase P36 rusa | Classe P36 russe | Russian Class P36 | Russian Class P36 | Rosyjska klasa P36 | Classe P36 Russa | Паровоз П36 | 러시안 클래스 P36 | 苏联P36型 | 俄羅斯 P36 型 |
| Russian Class PV | `6413684:VEHICLE_TRAIN_RUSSIAN_CLASS_PV_NAME` | Russian Class PV | Clase PV rusa | Classe PV russe | Russian Class PV | Russian Class PV | Rosyjska klasa PV | Classe PV Russa | Паровоз ПВ | 러시안 클래스 PV | 俄罗斯帝国PV型 | 俄羅斯 PV 型 |
| Russian Class S | `6435430:VEHICLE_TRAIN_RUSSIAN_CLASS_S_NAME` | Russian Class S | Clase S rusa | Classe S russe | Russian Class S | Russian Class S | Rosyjska klasa S | Classe S Russa | Паровоз С | 러시안 클래스 S | 俄罗斯帝国S型 | 俄羅斯 S 型 |
| Russian Class SCH | `6435430:VEHICLE_TRAIN_RUSSIAN_CLASS_SCH_NAME` | Russian Class SCH | Clase SCH rusa | Classe SCH russe | Russian Class SCH | Russian Class SCH | Rosyjska klasa SCH | Classe SCH Russa | Паровоз Щ | 러시안 클래스 SCH | 俄罗斯帝国Shch型 | 俄羅斯 SCH 型 |
| Russian Class SU | mo `VEHICLE_TRAIN_RUSSIAN_CLASS_SU_NAME` | Russische Baureihe SU | Clase rusa SU | Russian Class SU | Russian Class SU | Russische klasse SU | Rosyjska klasa SU | Classe SU Russa | СУ | 러시아 SU형 | 俄罗斯 SU 型 | 俄羅斯SU型 |
| Russian Class T Type 1 | `6413684:VEHICLE_TRAIN_RUSSIAN_CLASS_T_TYPE1_NAME` | Russian Class T Type 1 | Clase T tipo 1 rusa | Classe T Type 1 russe | Russian Class T Type 1 | Russian Class T Type 1 | Rosyjska klasa T, typ 1 | Classe T Tipo 1 Russa | Паровоз Т тип 1 | 러시안 클래스 T 타입 1 | 俄罗斯帝国T型1类 | 俄羅斯 T 型第 1 類 |
| Russian Class TE3 | `6435423:VEHICLE_TRAIN_RUSSIAN_CLASS_TE3_NAME` | Russian Class TE3 | Clase TE3 rusa | Classe TE3 russe | Russian Class TE3 | Russian Class TE3 | Rosyjska klasa TE3 | Classe TE3 Russa | ТЭ3 | 러시안 클래스 TE3 | 苏联TE3型 | 俄羅斯 TE3 型 |
| Russian Class V Type 1 | `6413684:VEHICLE_TRAIN_RUSSIAN_CLASS_V_TYPE1_NAME` | Russian Class V Type 1 | Clase V tipo 1 rusa | Classe V Type 1 russe | Russian Class V Type 1 | Russian Class V Type 1 | Rosyjska klasa V, typ 1 | Classe V Tipo 1 Russa | Паровоз В тип 1 | 러시안 클래스 V 타입 1 | 俄罗斯帝国V型1类 | 俄羅斯 V 型 1 類 |
| Russian Class VL80S | `6435423:VEHICLE_TRAIN_RUSSIAN_CLASS_VL80S_NAME` | Russian Class VL80S | Clase VL80S rusa | Classe VL80S russe | Russian Class VL80S | Russian Class VL80S | Rosyjska klasa VL80S | Classe VL80S Russa | ВЛ80С | 러시안 클래스 VL80S | 苏联VL80S型 | 俄羅斯 VL80S 型 |
| Russian Class YE | `6435430:VEHICLE_TRAIN_RUSSIAN_CLASS_YE_NAME` | Russian Class YE | Clase YE rusa | Classe YE russe | Russian Class YE | Russian Class YE | Rosyjska klasa YE | Classe YE Russa | Паровоз Е | 러시안 클래스 YE | 苏联Ye型 | 俄羅斯 YE 型 |
| Russian X-Series | mo `VEHICLE_TRAM_SERIES_X_NAME` | Russische X-Series | Serie X rusa | Russian X-Series | Russian X-Series | X-serie | Rosyjska seria X | Série X Russa | Серия Х (СССР) | 러시아 X-시리즈 | 俄罗斯 X 系列 | 俄羅斯X系 |
| San Diego Electric Trolley | `6413701:VEHICLE_TRAM_SAN_DIEGO_NAME` | San Diego Electric Trolley | San Diego Electric Trolley | Tramway électrique de San Diego | San Diego Electric Trolley | San Diego elektrische trolley | Elektryczne wagoniki w San Diego | Bonde Elétrico de San Diego | Электрический трамвай Сан-Диего | 샌디에이고 전기 트롤리 | 圣地亚哥有轨电车 | 聖地牙哥電動有軌電車 |
| Saurer C Type | mo `VEHICLE_TRUCK_SAURER_C_TYP_UNIV_NAME` | Saurer C-Typ | Saurer tipo C | Saurer C Type | Saurer Type C | Saurer C Type | Saurer typ C | Tipo C da Saurer | Saurer C Type | 자우어 C타입 | 绍雷尔C 型 | 薩烏爾C型 |
| Saurer C Type Tipper Truck | `6435460:VEHICLE_TRUCK_SAURER_C_TYP_TIPPER_NAME` | Saurer C Typ Tipper-Lkw | Camión volcador Saurer tipo C | Camion-benne Saurer Type C | Autocarro a cassone ribaltabile Saurer C Type | Saurer C-type kiepwagen | Wywrotka Saurer typu C | Caminhão Basculante Saurer Tipo C | Самосвал Saurer тип C | 사우어 C 타입 덤프트럭 | 卓朗C型自卸车 | 騷合 C 型砂石車 |
| Saurer C Type Truck with Side | `6435460:VEHICLE_TRUCK_SAURER_C_TYP_STAKE_NAME` | Saurer C Typ Rungen-Lkw | Camión de teleros Saurer tipo C | Camion à ranchers Saurer Type C | Saurer C Type con stanti laterali | Saurer C-type vrachtwagen met zijsteunen | Ciężarówka z bocznymi słupkami Saurer typu C | Caminhão Fueiro Saurer Tipo C | Saurer тип C с боковыми стойками | 사우어 C 타입 측대 트럭 | 卓郎C型拦板式卡车 | 騷合 C 型護欄貨車 |
| Saurer Tüscher | mo `VEHICLE_BUS_SAURER_TUESCHER_NAME` | Saurer Tüscher | Saurer Tüscher | Saurer Tüscher | Saurer Tüscher | Saurer Tüscher | Saurer Tüscher | Saurer Tüscher | Saurer Tüscher | 자우러 투에셰 | 绍雷尔-蒂舍尔 | 薩烏爾圖舍爾 |
| Scania-Vabis H15 | mo `VEHICLE_BUS_SCANIA_VABIS_H15_NAME` | Scania-Vabis H15 | Scania-Vabis H15 | Scania-Vabis H15 | Scania-Vabis H15 | Scania-Vabis H15 | Scania-Vabis H15 | H15 da Scania-Vabis | Scania-Vabis H15 | 스카니아-바비스 H15 | 斯堪尼亚-瓦比斯 H15 | 斯堪尼亞-瓦比斯H15 |
| Schaffhausen | `6435532:VEHICLE_SHIP_DS_SCHAFFHAUSEN_NAME` | Schaffhausen | Schaffhausen | Schaffhouse | Schaffhausen | Schaffhausen | Schaffhausen | Schaffhausen | Schaffhausen | 샤프하우젠 | 沙夫豪森号 | 沙夫豪森號 |
| Schneider PB2 | `6435463:VEHICLE_BUS_SCHNEIDER_PB2_NAME` | Schneider PB2 | Schneider PB2 | Schneider PB2 | Schneider PB2 | Schneider PB2 | Schneider PB2 | Schneider PB2 | Schneider PB2 | 슈나이더 PB2 | 施奈德PB2 | 施奈德 PB2 |
| Schöma Tm 2/2 | mo `VEHICLE_TRAM_SCHOEMA_GM_2_2_NAME` | Schöma Tm 2/2 | Schöma Tm 2/2 | Schöma Tm 2/2 | Schöma Tm 2/2 | Schöma Tm 2/2 | Schöma Tm 2/2 | Tm 2/2 da Schöma | Schöma Tm 2/2 | 쉐마 Tm 2/2 | 绍玛 Tm 2/2 | 舒馬Tm 2/2 |
| Shinjin Microbus | mo `VEHICLE_BUS_SHINJIN_MICRO_BUS_NAME` | Shinjin Mikrobus | Shinjin Microbus | Shinjin Microbus | Shinjin Microbus | Shinjin Microbus | Mikrobus Shinjin | Micro-ônibus da Shinjin | Shinjin Micro Bus | 신진 마이크로버스 | 新进微型客车 | 新進Microbus |
| Shinkansen 0 Series | mo `VEHICLE_TRAIN_SHINKANSEN_0S_BACK_NAME` | Shinkansen Baureihe 0 | Serie Shinkansen 0 | Shinkansen série 0 | Shinkansen Serie 0 | Shinkansen-serie 0 | Shinkansen seria 0 | Série Shinkansen 0 | Электропоезд серии 0 сети Синкансэн | 신칸센 0 시리즈 | 新干线 0 系列 | 新幹線0系 |
| Short 330 Sherpa | mo `VEHICLE_PLANE_SHORT_330_NAME` | Short 330 Sherpa | Short 330 Sherpa | Short 330 Sherpa | Short 330 Sherpa | Short 330 Sherpa | Short 330 Sherpa | Short 330 Sherpa | Short 330 Sherpa | 쇼트 330 셰르파 | 肖 特330“夏尔巴” | 孝特330雪爾帕 |
| Sikorsky S-64 Skycrane | mo `VEHICLE_HELICOPTER_SIKORSKY_S64_SKYCRANE_NAME` | Sikorsky S-64 Skycrane | Sikorsky S-64 Skycrane | Sikorsky S-64 Skycrane | Sikorsky S-64 Skycrane | Sikorsky S-64 Skycrane | Sikorsky S-64 Skycrane | S-64 Skycrane da Sikorsky | Sikorsky S-64 Skycrane | 시르코스키 S-64 스카이크레인 | 西科斯基 S-64 “空中吊车” | 塞考斯基S-64天空吊車 |
| Skoda 10 T | mo `VEHICLE_TRAM_SKODA_10T_NAME` | Skoda 10 T | Skoda 10 T | Škoda 10T | Skoda 10 T | Škoda 10 T | Skoda 10 T | 10 T da Skoda | Skoda 10 T | 스코다 10 T | 斯柯达 10T | Skoda 10 T |
| Small Horse Carriage | mo `VEHICLE_TRUCK_HORSE_CART_SMALL_NAME` | Kleines Pferdefuhrwerk | Carruaje tirado por caballos pequeño | Petit chariot hippomobile | Carro a cavalli piccolo | Kleine paardenkoets | Mały wóz konny | Carroça Puxada por Cavalos Pequena | Маленькая конная повозка | 소형 말마차 | 小型马车 | 小型馬車 |
| Solar Shuttle | mo `VEHICLE_SHIP_SOLAR_SHUTTLE_NAME` | Solar Shuttle | Transbordador solar | Solar Shuttle | Solar Shuttle | Solar Shuttle | Prom Solarny | Transporte Naval Solar | Паром на солнечной энергии | 솔라 셔틀 | “太阳快车”号 | 太陽能接駁船 |
| St.Petersburg LVS-86 | mo `VEHICLE_TRAM_LVS_86_NAME` | St. Petersburg LVS-86 | LVS-86 de San Petersburgo | St.Petersburg LVS-86 | St. Petersburg LVS-86 | LVS-86 | St.Petersburg LVS-86 | LVS-86 de São Petersburgo | ЛВС-86 (Санкт-Петербург) | 상트페테르부르크 LVS-86 | 圣彼得堡 LVS-86 | 聖彼得堡LVS-86 |
| Stadler Citylink | mo `VEHICLE_TRAM_STADLER_CITYLINK_NAME` | Stadler Citylink | Stadler Citylink | Stadler Citylink | Stadler Citylink | Stadler Citylink | Stadler Citylink | Citylink da Stadler | Stadler Citylink | 슈타들러 시티링크 | 施泰德 Citylink | 施泰德Citylink |
| Stadler Eurodual | mo `VEHICLE_TRAIN_EURODUAL_NAME` | Stadler Eurodual | Stadler Eurodual | Stadler Eurodual | Stadler Eurodual | Stadler Eurodual | Stadler Eurodual | Stadler EuroDual | Stadler Eurodual | 슈타들러 유로듀얼 | 施泰德 Eurodual | 施泰德Eurodual |
| Stadler TINA | mo `VEHICLE_TRAM_STADLER_TINA_NAME` | Stadler TINA | Stadler TINA | Stadler TINA | Stadler TINA | Stadler TINA | Stadler TINA | TINA da Stadler | Stadler TINA | 슈타들러 TINA | 施泰德 TINA | 施泰德TINA |
| Stagecoach | `6413690:VEHICLE_BUS_POSTKUTSCHE_NAME` | Postkutsche | Diligencia | Diligence | Diligenza | Postkoets | Dyliżans | Diligência | Дилижанс | 역마차 | 驿站马车 | 驛馬車 |
| Steam Tram | mo `VEHICLE_TRAM_DAMPFTRAM_NAME` | Dampftram | Tranvía de vapor | Tramway à vapeur | Tram a vapore | Stoomtram | Tramwaj parowy | Bonde a Vapor | Паровой трамвай | 증기 전차 | 蒸汽电车 | 蒸汽輕軌 |
| Steam Truck | mo `VEHICLE_TRUCK_STEAM_LORRY_UNIV_NAME` | Dampfkraftwagen | Camión de vapor | Camion à vapeur | Furgone a vapore | Stoomvrachtwagen | Ciężarówka parowa | Caminhão a Vapor | Паровой грузовик | 증기 트럭 | 蒸汽卡车 | 蒸汽卡車 |
| Sternwheeler | mo `VEHICLE_SHIP_STERNWHEELER_NAME` | Schaufelraddampfer | Barco de vapor de ruedas | Bateau à roue arrière | Battello a ruota di poppa | Hekwieler | Sternwheeler | Barco a Vapor com Rodas de Pás | Колесный пароход | 선미외륜선 | 尾轮船 | 尾輪船 |
| Sukhoi Superjet 100 | mo `VEHICLE_PLANE_SUKHOI_SUPERJET_100_NAME` | Sukhoi Superjet 100 | Sukhoi Superjet 100 | Sukhoi Superjet 100 | Sukhoi Superjet 100 | Soechoj Superjet 100 | Suchoj Superjet 100 | Superjet 100 da Sukhoi | Sukhoi Superjet 100 | 수호이 슈퍼젯 100 | 苏霍伊超级喷气机 100 | 蘇愷超級噴射機100 |
| Swiss Ge 2/2 | mo `VEHICLE_TRAM_SIG_GE_2_2_NAME` | Elektrolok Ge 2/2 | Ge 2/2 suizo | Swiss Ge 2/2 | Swiss Ge 2/2 | Ge 2/2 | Szwajcarska Ge 2/2 | Ge 2/2 Suíça | RhB Ge 2/2 | 스위스 Ge 2/2 | 瑞士 Ge 2/2 | 瑞士Ge 2/2 |
| Swiss Re 4/4 I | mo `VEHICLE_TRAIN_RE_44I_NAME` | Re 4/4 I | Re 4/4 I suizo | Swiss Re 4/4 I | Swiss Re 4/4 I | Re 4/4 I | Szwajcarska Re 4/4 I | Re 4/4 I Suíça | SBB Re 4/4 I | 스위스 Re 4/4 I | 瑞士 Re 4/4 I | 瑞士Re 4/4 I |
| Swiss Re 450 DPZ | mo `VEHICLE_TRAIN_RE_450_FRONT_NAME` | Re 450 DPZ | Re 450 DPZ suizo | Swiss Re 450 DPZ | Swiss Re 450 DPZ | Re 450 DPZ | Szwajcarska Re 450 DPZ | Re 450 DPZ Suíça | SBB Re 450 DPZ | 스위스 Re 450 DPZ | 瑞士 Re450 DPZ | 瑞士Re 450 DPZ |
| Sydfart | mo `VEHICLE_SHIP_SYDFART_NAME` | Sydfart | Sydfart | Sydfart | Sydfart | Sydfart | Sydfart | Sydfart | Sydfart | 시드파르트 | 西德法特号 | 南航號 |
| Sydney 24s Motor Car | mo `VEHICLE_TRAM_FREIGHTCAR_24S_NAME` | Sydney 24s Triebwagen | Coche motor Sydney 24s | Motrice Sydney 24s | Motrice Sydney 24s | Goederenmotorwagen 24s | Wagon silnikowy Sydney 24s | Bonde de Carga 24s de Sydney | Моторный вагон 24s (Сидней) | 시드니 24 시리즈 전동차 | 悉尼 24s 动力车厢 | 雪梨24s動力電車 |
| Talbot Talent 1 | mo `VEHICLE_TRAIN_TALENT1_NAME` | Talbot Talent 1 | Talbot Talent 1 | Talbot Talent 1 | Talbot Talent 1 | Talbot Talent 1 | Talbot Talent 1 | Talbot Talent 1 | Talbot Talent 1 | 탤벗 탤런트 1 | 塔尔博特-塔兰特 1 型 | 塔爾博特Talent 1 |
| Tatra T4 | mo `VEHICLE_TRAM_TATRA_T4_NAME` | Tatra T4 | Tatra T4 | Tatra T4 | Tatra T4 | Tatra T4 | Tatra T4 | T4 da Tatra | Татра Т4 | 타트라 T4 | 塔特拉T4 | 塔特拉T4 |
| Ten Wheeler | `6413697:VEHICLE_TRAIN_TEN_WHEELER_NAME` | Ten Wheeler | Ten Wheeler | Ten-wheel | Ten Wheeler | **Ten Wheeler** | **Ten Wheeler** | Locomotiva de Dez Rodas | **«Десятиколёсный»** | 텐 휠러 | **十轮型** | 十輪火車頭 |
| Terra Nova | mo `VEHICLE_SHIP_TERRA_NOVA_NAME` | Terra Nova | Terra Nova | Terra Nova | Terra Nova | Terra Nova | Terra Nova | Terra Nova | Terra Nova | 테라 노바 | 泰拉诺瓦号 | 新大地號 |
| Tesla Semi | mo `VEHICLE_TRUCK_TESLA_SEMI_NAME` | Tesla Semi | Tesla Semi | Tesla Semi | Tesla Semi | Tesla Semi | Tesla Semi | Semirreboque da Tesla | Tesla Semi | 테슬라 세미 | 特斯拉 Semi | 特斯拉Semi |
| TGV Atlantique | 固定 | TGV Atlantique | TGV Atlantique | TGV Atlantique | TGV Atlantique | TGV Atlantique | TGV Atlantique | TGV Atlantique | TGV Atlantique | TGV Atlantique | TGV Atlantique | TGV Atlantique |
| TGV Duplex | mo `VEHICLE_TRAIN_TGV_FRONT_NAME` | TGV Duplex | TGV Duplex | TGV Duplex | TGV Duplex | TGV Duplex | TGV Duplex | TGV Duplex | TGV Duplex | TGV 듀플렉스 | TGV 双层列车 | TGV Duplex |
| TGV PSE | 固定 | TGV PSE | TGV PSE | TGV PSE | TGV PSE | TGV PSE | TGV PSE | TGV PSE | TGV PSE | TGV PSE | TGV PSE | TGV PSE |
| Tora Coaster Ship | mo `VEHICLE_SHIP_TORA_TYP_NAME` | Tora Küstenschiff | Barco costero Tora | Tora Coaster Ship | Nave da cabotaggio Tora | Tora-coaster | Kabotażowiec Tora | Navio Costeiro Tora | Каботажное судно Tora | 토라 연안 운송선 | Tora 沿海货船 | Tora近海貨船 |
| Toronto CRLV | mo `VEHICLE_TRAM_TORONTO_CLRV_NAME` | Toronto CRLV | Toronto CRLV | Toronto CLRV | CRLV di Toronto | Toronto CRLV | Toronto CRLV | CRLV de Toronto | Toronto CRLV | 토론토 CRLV | 多伦多CLRV | 多倫多CRLV |
| Toronto PCC A-7 | `6435457:VEHICLE_TRAM_PCC_A_7_NAME` | Toronto PCC A-7 | Toronto PCC A-7 | Toronto PCC A-7 | Toronto PCC A-7 | Toronto PCC A-7 | Toronto PCC A-7 | Toronto PCC A-7 | PCC A-7 «Торонто» | 토론토 PCC A-7 | 多伦多 PCC A-7 | 多倫多 PCC A-7 |
| Toyama 8000 | mo `VEHICLE_TRAM_TOYAMA_8000_NAME` | Toyama 8000 | Toyama 8000 | Toyama 8000 | Toyama 8000 | Toyama 8000 | Toyama 8000 | Toyama 8000 | Toyama 8000 | 토야마 8000 | 富山8000 | 富山8000 |
| Troika | `6413690:VEHICLE_BUS_TROIKA_NAME` | Troika | Troika | Troïka | Troika | Trojka | Trojka | Troika | Тройка | 트로이카 | 三驾马车 | 三駕馬車 |
| Tupolev Tu-204 | mo `VEHICLE_PLANE_TUPOLEV_TU_204_NAME` | Tupolev Tu-204 | Tupolev Tu-204 | Tupolev Tu-204 | Tupolev Tu-204 | Toepolev Tu-204 | Tupolew Tu-204 | Tu-204 da Tupolev | Ту-204 | 투폴레프 Tu-204 | 图波列夫 图-204 | 圖波列夫Tu-204 |
| Tupolev Tu-204C Freighter | mo `VEHICLE_PLANE_TUPOLEV_TU_204_CARGO_NAME` | Tupolev Tu-204C Frachter | Tupolev Tu-204C Freighter | Avion-cargo Tupolev Tu-204C | Tupolev Tu-204C cargo | Toepolev Tu-204C (vracht) | Tupolew Tu-204C towarowy | Tu-204C Freighter da Tupolev | Грузовой Ту-204С | 투폴레프 Tu-204C 화물기 | 图波列夫图-204C 货机 | 圖波列夫Tu-204C運輸機 |
| Twin Coach 44-S | `6435463:VEHICLE_BUS_TWIN_COACH_NAME` | Twin Coach 44-S | Twin Coach 44-S | Twin Coach 44-S | Twin Coach 44-S | Twin Coach 44-S | Twin Coach 44-S | Twin Coach 44-S | Twin Coach 44-S | 트윈 코치 44-S | Twin Coach 44-S | Twin Coach 44-S |
| Uerdingen Railbus | mo `VEHICLE_TRAIN_SCHIENENBUS_NAME` | Uerdinger Schienenbus | Ferrobús Uerdingen | Autorail Uerdingen | Uerdingen Railbus | Uerdinger Railbus | Szynobus Uerdingen | Ônibus Ferroviário | Рельсовый автобус Uerdingen | 우르딩겐 레일버스 | 乌尔丁根轨道巴士 | 烏丁根鐵路巴士 |
| Vickers J6860 Victoria | mo `VEHICLE_PLANE_VICKERS_VICTORIA_NAME` | Vickers J6860 Victoria | Vickers J6860 Victoria | Vickers J6860 Victoria | Vickers J6860 Victoria | Vickers J6860 Victoria | Vickers J6860 Victoria | J6860 Victoria da Vickers | Vickers J6860 Victoria | 빅커스 J6860 빅토리아 | 维克斯 J6860 “维多利亚” | 維克斯J6860維多利亞 |
| Vienna Type LH | mo `VEHICLE_TRAM_TYPE_LH_NAME` | Wien Type LH | Tipo LH de Viena | Vienna Type LH | Vienna Type LH | Type LH | Vienna Type LH | Tipo LH de Viena | LH (Вена) | 빈 타입 LH | 维也纳 LH 型 | 維也納LH型 |
| Virgo Towboat | mo `VEHICLE_SHIP_VIRGO_UNIVERSAL_NAME` | Virgo Schubboot | Remolcador Virgo | Virgo Towboat | Spintore Virgo | Virgo (duwboot) | Holownik Virgo | Rebocador Virgo | Буксир «Дева» | 버고 예인선 | 处女座号拖船 | 處女座拖船 |
| Volvo 5000 | `6435435:VEHICLE_BUS_VOLVO_5000_NAME` | Volvo 5000 | Volvo 5000 | Volvo 5000 | Volvo 5000 | Volvo 5000 | Volvo 5000 | Volvo 5000 | Volvo 5000 | 볼보 5000 | 沃尔沃 5000 | 富豪 5000 |
| Volvo FH12 | 型抜き `VEHICLE_TRUCK_VOLVO_FH12_TANK_NAME` | Volvo FH12 | Volvo FH12 | Volvo FH12 | Volvo FH12 | Volvo FH12 | Volvo FH12 | FH12 da Volvo | Volvo FH12 | 볼보 FH12 | 沃尔沃 FH12 | 富豪FH12 |
| Votrans Towboat Cargo | mo `VEHICLE_SHIP_VOTRANS_UNIVERSAL_NAME` | Votrans Güterschubboot | Remolcador de cargamento Votrans | Remorqueur-cargo Votrans | Spintore da carico Votrans | Votrans (vrachtduwboot) | Holownik towarowy Votrans | Rebocador Votrans | Грузовой буксировщик Votrans | 보트랜스 화물 예인선 | Votrans 拖船式货轮 | Votrans貨運拖船 |
| Votrans Towboat Tanker | mo `VEHICLE_SHIP_VOTRANS_TANKER_NAME` | Votrans Tankerschubboot | Remolcador petrolero Votrans | Remorqueur-citerne Votrans | Spintore cisterna Votrans | Votrans (tankerduwboot) | Holownik tankowiec Votrans | Rebocador de Petroleiro Votrans | Танкер-буксировщик Votrans | 보트랜스 탱커 예인선 | Votrans 拖船式油轮 | Votrans儲槽拖船 |
| Waimarie | mo `VEHICLE_SHIP_WAIMARIE_NAME` | Waimarie | Waimarie | Waimarie | Waimarie | Waimarie | Waimarie | Waimarie | Waimarie | 와이마리에 | 怀玛丽号 | 懷瑪麗號 |
| Wilhelm I | `6435532:VEHICLE_SHIP_WILHELM_V3_NAME` | Wilhelm | Wilhelm I | Wilhelm I | Wilhelm I | Wilhelm I | Wilhelm I | Wilhelm I | Wilhelm I | 빌헬름 I | 威廉一世号 | 威廉一世號 |
| Wopper | mo `VEHICLE_SHIP_WOPPER_NAME` | Wopper | Wopper | Wopper | Wopper | Wopper | Wopper | Wopper | Wopper | 와퍼 | 沃珀号 | 沃珀 |
| Wright StreetCar | mo `VEHICLE_BUS_WRIGHT_STREETCAR_NAME` | Wright StreetCar | Wright StreetCar | Wright StreetCar | Wright StreetCar | Wright StreetCar | Wright StreetCar | Wright StreetCar | Wright StreetCar | 라이트 스트리트카 | 赖特StreetCar | 懷特街車 |
| Yara Birkeland | mo `VEHICLE_SHIP_YARA_BIRKELAND_NAME` | Yara Birkeland | Yara Birkeland | Yara Birkeland | Yara Birkeland | Yara Birkeland | Yara Birkeland | Yara Birkeland | Yara Birkeland | 야라 버클랜드 | 雅拉·比尔克兰号 | 亞拉伯克蘭號 |
| Yellow Coach Model W | mo `VEHICLE_BUS_YELLOW_W_NAME` | Yellow Coach Modell W | Modelo W de Yellow Coach | Yellow Coach Model W | Yellow Coach Model W | Yellow Coach Model W | Yellow Coach Model W | Yellow Coach Model W | Yellow Coach Model W | 옐로우 코치 모델 W | 黄色长途客车 W 型 | Yellow Coach W型 |
| ZIS-150 | 型抜き `VEHICLE_TRUCK_ZIS_150_STAKE_NAME` | ZIS-150 | ZIS-150 | ZIS-150 | ZIS-150 | ZIS-150 | ZIS-150 | 150 da ZIS | ЗИС-150 | ZIS-150 | ZIS-150 | ZIS-150 |
| ZIS-150 Tank Truck | `6435460:VEHICLE_TRUCK_ZIS_150_TANKER_NAME` | ZIS-150 Tank-Lkw | Camión cisterna ZIS-150 | Camion-citerne ZIS-150 | Autocisterna ZIS-150 | ZIS-150 tankwagen | Cysterna ZIS-150 | Caminhão-tanque ZIS-150 | Цистерна ЗИС-150 | ZIS-150 유조 트럭 | ZIS-150罐式卡车 | ZIS-150 油罐車 |
| Zis-155 | `6435410:VEHICLE_BUS_ZIS_155_NAME` | ZIS-155 | ZIS-155 | ZIS-155 | ZIS-155 | Zis-155 | ZIS-155 | Zis-155 | ЗИС-155 | ZIS-155 | Zis-155 | ZIS-155 |
| Zoroaster | `6435532:VEHICLE_SHIP_ZOROASTER_V2_NAME` | Zoroaster | Zoroaster | Zoroaster | Zoroaster | Zoroaster | Zoroaster | Zoroaster | «Зороастр» | 조로아스터 | 琐罗亚斯德号 | 瑣羅亞斯德號 |
| Zuhai GTQ | mo `VEHICLE_BUS_ZUHAI_GTQ_6186BEVBT3_NAME` | Zuhai GTQ | Zuhai GTQ | Zuhai GTQ | Zuhai GTQ | Zuhai GTQ | Zuhai GTQ | Zuhai GTQ | Zuhai GTQ | 주하이 GTQ | 珠海广通 GTQ | 珠海GTQ |
| Zurich Be 4/6 Mirage | mo `VEHICLE_TRAM_BE4_6MIRAGE_NAME` | Zürich Be 4/6 Mirage | Be 4/6 Mirage de Zúrich | Zurich Be 4/6 Mirage | Zurich Be 4/6 Mirage | Be 4/6 Mirage | Zurich Be 4/6 Mirage | Be 4/6 Mirage de Zurique | Be 4/6 Mirage (Цюрих) | 취리히 Be 4/6 미라주 | 苏黎世 Be 4/6 “幻影” | 蘇黎世Be 4/6幻象 |

- Small Ferry と Motor Launch は AoM の船（§2）。
- 「Saurer C Type Truck with Side」は、英語の一覧で終わりの Stakes が落ちた形。訳はゲームの正しい名前のほうを使う。
- 「Tatra T4 (passenger)」「Tatra T4 (Box, Bulk, Stakes, Tank)」は、Tatra T4 の訳に、下の語を括弧で付ける。

一覧の行の語:

| en | ja | de | es | fr | it | nl | pl | pt_BR | ru | ko | zh_CN | zh_TW |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| bus | バス | Bus | autobús | bus | autobus | bus | autobus | ônibus | автобус | 버스 | 公交车 | 公車 |
| truck | トラック | Lkw | camión | camion | camion | vrachtwagen | ciężarówka | caminhão | грузовик | 트럭 | 卡车 | 卡車 |
| tram | トラム | Tram | tranvía | tramway | tram | tram | tramwaj | bonde | трамвай | 전차 | 有轨电车 | 輕軌 |
| locomotive | 機関車 | Lokomotive | locomotora | locomotive | locomotiva | locomotief | lokomotywa | locomotiva | локомотив | 기관차 | 机车 | 機車頭 |
| electric train set | 電車 | Elektrotriebzug | tren eléctrico | automotrice électrique | elettrotreno | elektrisch treinstel | elektryczny zespół trakcyjny | trem-unidade elétrico | электропоезд | 전동차 | 电力动车组 | 電聯車 |
| diesel train set | 気動車 | Dieseltriebzug | tren diésel | automotrice diesel | treno diesel | dieseltreinstel | spalinowy zespół trakcyjny | trem-unidade a diesel | дизель-поезд | 디젤 동차 | 柴油动车组 | 柴聯車 |
| ship | 船 | Schiff | barco | navire | nave | schip | statek | navio | судно | 선박 | 船舶 | 船舶 |
| aircraft | 飛行機 | Flugzeug | avión | avion | aeroplano | vliegtuig | samolot | avião | самолет | 비행기 | 飞机 | 飛機 |
| helicopter | ヘリコプター | Helikopter | helicóptero | hélicoptère | elicottero | helikopter | helikopter | helicóptero | вертолет | 헬리콥터 | 直升机 | 直升機 |
| steam | 蒸気 | Dampf | vapor | vapeur | vapore | stoom | parowy | vapor | паровой | 증기 | 蒸汽 | 蒸汽 |
| electric | 電気 | elektrisch | eléctrico | électrique | elettrico | elektrisch | elektryczny | elétrico | электрический | 전기 | 电动 | 電氣 |
| combustion | 内燃 | Verbrennungsmotor | combustión | thermique | a combustione | verbrandingsmotor | spalinowy | a combustão | ДВС | 내연 | 内燃 | 內燃 |
| diesel | ディーゼル | Diesel | diésel | diesel | diesel | diesel | diesel | diesel | дизель | 디젤 | 柴油 | 柴油 |
| horse | 馬 | Pferd | caballo | cheval | cavallo | paard | konny | cavalo | конная тяга | 말 | 马 | 馬匹 |
| {n} passengers | 旅客 {n} | Passagiere: {n} | pasajeros: {n} | passagers : {n} | passeggeri: {n} | reizigers: {n} | pasażerowie: {n} | passageiros: {n} | пассажиры: {n} | 승객 {n} | 乘客 {n} | 乘客 {n} |
| {n} cargo | 貨物 {n} | Güter: {n} | cargamento: {n} | fret : {n} | carico: {n} | vracht: {n} | towar: {n} | carga: {n} | груз: {n} | 화물 {n} | 货物 {n} | 貨物 {n} |
| {n} goods | 商品 {n} | Stückgut: {n} | mercancías: {n} | marchandises : {n} | merci generiche: {n} | goederen: {n} | produkty: {n} | mercadorias: {n} | товары: {n} | 상품 {n} | 货品 {n} | 一般貨物 {n} |
| Box | 箱型 | Kasten | de caja | fourgon | a carro chiuso | gesloten | skrzyniowy | fechado | товары | 박스 | 货箱型 | 箱型 |
| Bulk | ばら積み | Kipper | a granel | benne | per merci sfuse | bulk | otwarty | a granel | сыпучий груз | 벌크 | 散装型 | 散料 |
| Stakes | ステーク付き | Rungen | de estacas | ridelles | con piantoni | plat | platforma | plataforma | негабаритный груз | 기둥식 | 桩柱型 | 欄板 |
| Tank | タンク | Tanker | de cisterna | citerne | con cisterna | tank | cysterna | tanque | жидкий груз | 탱크식 | 油罐型 | 儲槽 |
| off sale | 販売終了 | nicht mehr im Verkauf | fuera de venta | fin de vente | ritirato dalla vendita | niet meer te koop | wycofane ze sprzedaży | fora de venda | снято с продажи | 판매 종료 | 停售 | 停售 |
| vanilla's first … | バニラで最初の… | erster … in Vanilla | primer … en vanilla | premier … de vanilla | primo … di vanilla | eerste … in vanilla | pierwszy … w vanilla | primeiro … do vanilla | первый … в оригинале | 바닐라 최초의 … | 原版中的首款…… | 原版中的首款…… |
| the … of the background | 時代背景の… | aus dem Hintergrundtext | del texto de contexto | du texte de contexte | del testo di contesto | uit de achtergrondtekst | z opisu tła | do texto de contexto | из предыстории | 배경 글에 나온 … | 背景文中的…… | 背景文中的…… |

- bus から horse までは §1・§2 の語。combustion の列は、欄が狭いので短い形。

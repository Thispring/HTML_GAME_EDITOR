#pragma once

// 번역표. 첫 칸의 영어 문구로 찾는다. 한국어는 코드의 Tr() 안에 영어와 나란히 적는다.
// 줄이 빠지거나 %@, %ld 같은 자리 표시가 다르면 빌드가 실패한다(Language.h).
// 단위 "s" 앞에 빈칸이 있는 언어는 "6.52 s"처럼 띄어 쓰는 언어다.
enum TranslationColumn { kEnglish, kJapanese, kChineseSimplified, kChineseTraditional, kSpanish, kPortuguese, kFrench, kGerman, kRussian, kTranslationColumns };

inline constexpr const char* kTranslations[][kTranslationColumns] = {
    // 메뉴와 툴바
    {"Quit HTML Game Editor",
     "HTML Game Editorを終了", "退出 HTML Game Editor", "結束 HTML Game Editor", "Salir de HTML Game Editor",
     "Encerrar HTML Game Editor", "Quitter HTML Game Editor", "HTML Game Editor beenden", "Завершить HTML Game Editor"},
    {"Run", "実行", "运行", "執行", "Ejecutar", "Executar", "Exécution", "Ausführen", "Запуск"},
    {"Play/Pause", "再生/一時停止", "播放/暂停", "播放/暫停", "Reproducir/Pausar", "Reproduzir/Pausar", "Lecture/Pause", "Abspielen/Pause", "Пуск/Пауза"},
    {"Play", "再生", "播放", "播放", "Reproducir", "Reproduzir", "Lecture", "Abspielen", "Пуск"},
    {"Pause", "一時停止", "暂停", "暫停", "Pausar", "Pausar", "Pause", "Pause", "Пауза"},
    {"Next Frame", "次のフレーム", "下一帧", "下一影格", "Fotograma siguiente", "Próximo quadro", "Image suivante", "Nächster Frame", "Следующий кадр"},
    {"Restart", "最初から", "重新开始", "重新開始", "Reiniciar", "Reiniciar", "Recommencer", "Neu starten", "Сначала"},
    {"File", "ファイル", "文件", "檔案", "Archivo", "Arquivo", "Fichier", "Ablage", "Файл"},
    {"New Window", "新規ウインドウ", "新建窗口", "新增視窗", "Ventana nueva", "Nova janela", "Nouvelle fenêtre", "Neues Fenster", "Новое окно"},
    {"Close Window", "ウインドウを閉じる", "关闭窗口", "關閉視窗", "Cerrar ventana", "Fechar janela", "Fermer la fenêtre", "Fenster schließen", "Закрыть окно"},
    {"View", "表示", "显示", "顯示方式", "Visualización", "Visualizar", "Présentation", "Darstellung", "Вид"},
    {"Show/Hide Game List", "ゲーム一覧を表示/隠す", "显示/隐藏游戏列表", "顯示/隱藏遊戲列表", "Mostrar/Ocultar lista de juegos", "Mostrar/Ocultar lista de jogos", "Afficher/Masquer la liste des jeux", "Spieleliste ein-/ausblenden", "Показать/Скрыть список игр"},
    {"Window", "ウインドウ", "窗口", "視窗", "Ventana", "Janela", "Fenêtre", "Fenster", "Окно"},
    {"Minimize", "しまう", "最小化", "縮到最小", "Minimizar", "Minimizar", "Placer dans le Dock", "Im Dock ablegen", "Убрать в Dock"},
    {"Zoom", "拡大/縮小", "缩放", "縮放", "Zoom", "Zoom", "Réduire/Agrandir", "Zoomen", "Изменить масштаб"},
    {"Import Game…", "ゲームを読み込む…", "导入游戏…", "匯入遊戲…", "Importar juego…", "Importar jogo…", "Importer un jeu…", "Spiel importieren …", "Импортировать игру…"},
    {"Import", "読み込む", "导入", "匯入", "Importar", "Importar", "Importer", "Importieren", "Импортировать"},
    {"Save Memo", "メモを保存", "保存备注", "儲存備註", "Guardar nota", "Salvar nota", "Enregistrer la note", "Notiz sichern", "Сохранить заметку"},
    {"Edit", "編集", "编辑", "編輯", "Edición", "Editar", "Édition", "Bearbeiten", "Правка"},
    {"Undo", "取り消す", "撤销", "還原", "Deshacer", "Desfazer", "Annuler", "Widerrufen", "Отменить"},
    {"Redo", "やり直す", "重做", "重做", "Rehacer", "Refazer", "Rétablir", "Wiederholen", "Повторить"},
    {"Cut", "カット", "剪切", "剪下", "Cortar", "Cortar", "Couper", "Ausschneiden", "Вырезать"},
    {"Copy", "コピー", "拷贝", "拷貝", "Copiar", "Copiar", "Copier", "Kopieren", "Скопировать"},
    {"Paste", "ペースト", "粘贴", "貼上", "Pegar", "Colar", "Coller", "Einsetzen", "Вставить"},
    {"Select All", "すべてを選択", "全选", "全選", "Seleccionar todo", "Selecionar tudo", "Tout sélectionner", "Alles auswählen", "Выбрать все"},
    {"Loading", "読み込み中", "正在加载", "載入中", "Cargando", "Carregando", "Chargement", "Lädt", "Загрузка"},
    {"Playing", "再生中", "播放中", "播放中", "En marcha", "Em execução", "En lecture", "Läuft", "Идёт"},
    {"Paused", "停止中", "已暂停", "已暫停", "En pausa", "Pausado", "En pause", "Pausiert", "На паузе"},
    {"Frame", "フレーム", "帧", "影格", "Fotograma", "Quadro", "Image", "Frame", "Кадр"},
    {"Time", "時間", "时间", "時間", "Tiempo", "Tempo", "Temps", "Zeit", "Время"},
    {"s", "秒", "秒", "秒", " s", " s", " s", " s", " с"},

    // 게임 목록과 불러오기
    {"Open in New Window", "新規ウインドウで開く", "在新窗口中打开", "在新視窗中打開", "Abrir en una ventana nueva", "Abrir em nova janela", "Ouvrir dans une nouvelle fenêtre", "In neuem Fenster öffnen", "Открыть в новом окне"},
    {"Choose a game from the list on the left.",
     "左の一覧からゲームを選択してください。", "请从左侧列表中选择游戏。", "請從左側列表中選擇遊戲。", "Elige un juego de la lista de la izquierda.",
     "Escolha um jogo na lista à esquerda.", "Choisissez un jeu dans la liste de gauche.", "Wähle links ein Spiel aus der Liste.", "Выберите игру в списке слева."},
    {"Recent Games", "最近のゲーム", "最近的游戏", "最近的遊戲", "Juegos recientes", "Jogos recentes", "Jeux récents", "Letzte Spiele", "Недавние игры"},
    {"Test Games", "テスト用ゲーム", "测试游戏", "測試遊戲", "Juegos de prueba", "Jogos de teste", "Jeux de test", "Testspiele", "Тестовые игры"},
    {"Error", "エラー", "错误", "錯誤", "Error", "Erro", "Erreur", "Fehler", "Ошибка"},
    {"Choose a game folder or its starting HTML file.",
     "ゲームのフォルダ、または開始HTMLファイルを選択してください。", "请选择游戏文件夹或起始 HTML 文件。", "請選擇遊戲檔案夾或起始 HTML 檔案。",
     "Elige la carpeta del juego o su archivo HTML inicial.", "Escolha a pasta do jogo ou o arquivo HTML inicial.",
     "Choisissez le dossier du jeu ou son fichier HTML de départ.", "Wähle den Spielordner oder die HTML-Startdatei.",
     "Выберите папку игры или её начальный HTML-файл."},
    {"No index.html in %@. Choose the starting HTML file instead.",
     "%@にindex.htmlがありません。開始HTMLファイルを直接選択してください。", "%@ 中没有 index.html。请直接选择起始 HTML 文件。", "%@ 中沒有 index.html。請直接選擇起始 HTML 檔案。",
     "No hay index.html en %@. Elige directamente el archivo HTML inicial.", "Não há index.html em %@. Escolha diretamente o arquivo HTML inicial.",
     "Aucun index.html dans %@. Choisissez directement le fichier HTML de départ.", "Kein index.html in %@. Wähle stattdessen die HTML-Startdatei.",
     "В папке %@ нет index.html. Выберите начальный HTML-файл."},
    {"Could not start the local server.",
     "ローカルサーバーを起動できませんでした。", "无法启动本地服务器。", "無法啟動本機伺服器。", "No se pudo iniciar el servidor local.",
     "Não foi possível iniciar o servidor local.", "Impossible de démarrer le serveur local.", "Der lokale Server konnte nicht gestartet werden.",
     "Не удалось запустить локальный сервер."},
    {"The game process ended. Please reload the game.",
     "ゲームのプロセスが終了しました。もう一度読み込んでください。", "游戏进程已结束。请重新加载游戏。", "遊戲程序已結束。請重新載入遊戲。",
     "El proceso del juego terminó. Vuelve a cargar el juego.", "O processo do jogo foi encerrado. Recarregue o jogo.",
     "Le processus du jeu s’est arrêté. Rechargez le jeu.", "Der Spielprozess wurde beendet. Bitte lade das Spiel neu.",
     "Процесс игры завершился. Загрузите игру заново."},
    {"Blocked navigation to an external page: %@",
     "外部ページへの移動を止めました: %@", "已阻止跳转到外部页面：%@", "已阻止前往外部頁面：%@", "Se bloqueó el acceso a una página externa: %@",
     "Acesso a uma página externa bloqueado: %@", "Accès à une page externe bloqué : %@", "Aufruf einer externen Seite blockiert: %@",
     "Переход на внешнюю страницу заблокирован: %@"},
    {"This Mac does not support Metal.",
     "このMacはMetalに対応していません。", "此 Mac 不支持 Metal。", "此 Mac 不支援 Metal。", "Este Mac no es compatible con Metal.",
     "Este Mac não é compatível com Metal.", "Ce Mac ne prend pas en charge Metal.", "Dieser Mac unterstützt Metal nicht.", "Этот Mac не поддерживает Metal."},
    {"OK", "OK", "好", "好", "Aceptar", "OK", "OK", "OK", "ОК"},
    {"Cancel", "キャンセル", "取消", "取消", "Cancelar", "Cancelar", "Annuler", "Abbrechen", "Отменить"},

    // 메모
    {"New Memo", "新規メモ", "新建备注", "新增備註", "Nota nueva", "Nova nota", "Nouvelle note", "Neue Notiz", "Новая заметка"},
    {"Edit Memo %ld", "メモ%ldを編集", "编辑备注 %ld", "編輯備註 %ld", "Editar nota %ld", "Editar nota %ld", "Modifier la note %ld", "Notiz %ld bearbeiten", "Изменить заметку %ld"},
    {"Pause the game, then click what you want to change.",
     "ゲームを一時停止し、変更したい場所をクリックしてください。", "暂停游戏，然后点按要修改的位置。", "暫停遊戲，然後按一下要修改的位置。",
     "Pausa el juego y haz clic en lo que quieras cambiar.", "Pause o jogo e clique no que deseja alterar.",
     "Mettez le jeu en pause, puis cliquez sur ce que vous voulez modifier.", "Pausiere das Spiel und klicke auf das, was du ändern möchtest.",
     "Поставьте игру на паузу и нажмите на то, что хотите изменить."},
    {"Memo on Whole Screen", "画面全体にメモ", "为整个画面添加备注", "為整個畫面加上備註", "Nota sobre toda la pantalla", "Nota sobre a tela inteira", "Note sur tout l’écran", "Notiz zum ganzen Bildschirm", "Заметка ко всему экрану"},
    {"Whole screen", "画面全体", "整个画面", "整個畫面", "Toda la pantalla", "Tela inteira", "Tout l’écran", "Ganzer Bildschirm", "Весь экран"},
    {"What to change", "変更する内容", "要修改的内容", "要修改的內容", "Qué cambiar", "O que alterar", "À modifier", "Was geändert werden soll", "Что изменить"},
    {"What to keep", "変更しないこと", "要保留的内容", "要保留的內容", "Qué conservar", "O que manter", "À conserver", "Was gleich bleiben soll", "Что сохранить"},
    {"What to keep (optional)", "変更しないこと（任意）", "要保留的内容（可选）", "要保留的內容（選填）", "Qué conservar (opcional)", "O que manter (opcional)", "À conserver (facultatif)", "Was gleich bleiben soll (optional)", "Что сохранить (необязательно)"},
    {"Save", "保存", "保存", "儲存", "Guardar", "Salvar", "Enregistrer", "Sichern", "Сохранить"},
    {"Close", "閉じる", "关闭", "關閉", "Cerrar", "Fechar", "Fermer", "Schließen", "Закрыть"},
    {"Image", "画像", "图片", "圖片", "Imagen", "Imagem", "Image", "Bild", "Снимок"},
    {"Delete", "削除", "删除", "刪除", "Eliminar", "Apagar", "Supprimer", "Löschen", "Удалить"},
    {"Saved Memos", "保存したメモ", "已保存的备注", "已儲存的備註", "Notas guardadas", "Notas salvas", "Notes enregistrées", "Gesicherte Notizen", "Сохранённые заметки"},
    {"No memos yet.", "メモはまだありません。", "还没有备注。", "還沒有備註。", "Aún no hay notas.", "Ainda não há notas.", "Aucune note pour l’instant.", "Noch keine Notizen.", "Заметок пока нет."},
    {"Discard the memo you are writing?",
     "作成中のメモを破棄しますか？", "要放弃正在编写的备注吗？", "要捨棄正在撰寫的備註嗎？", "¿Descartar la nota que estás escribiendo?",
     "Descartar a nota que você está escrevendo?", "Abandonner la note en cours ?", "Die aktuelle Notiz verwerfen?", "Удалить незаконченную заметку?"},
    {"Unsaved text cannot be recovered.",
     "保存していない内容は元に戻せません。", "未保存的内容无法恢复。", "未儲存的內容無法復原。", "El texto sin guardar no se puede recuperar.",
     "O texto não salvo não pode ser recuperado.", "Le texte non enregistré ne pourra pas être récupéré.", "Nicht gesicherter Text kann nicht wiederhergestellt werden.",
     "Несохранённый текст нельзя восстановить."},
    {"Keep Writing", "作成を続ける", "继续编写", "繼續撰寫", "Seguir escribiendo", "Continuar escrevendo", "Continuer", "Weiterschreiben", "Продолжить"},
    {"Discard", "破棄", "放弃", "捨棄", "Descartar", "Descartar", "Abandonner", "Verwerfen", "Удалить"},
    {"Could not take a screenshot.",
     "スクリーンショットを作成できませんでした。", "无法截取屏幕快照。", "無法擷取截圖。", "No se pudo hacer la captura.", "Não foi possível capturar a tela.",
     "Impossible de faire une capture d’écran.", "Bildschirmfoto konnte nicht erstellt werden.", "Не удалось сделать снимок экрана."},
    {"Could not save", "保存できませんでした", "无法保存", "無法儲存", "No se pudo guardar", "Não foi possível salvar", "Enregistrement impossible", "Sichern fehlgeschlagen", "Не удалось сохранить"},
    {"Memo updated.", "メモを更新しました。", "备注已更新。", "備註已更新。", "Nota actualizada.", "Nota atualizada.", "Note mise à jour.", "Notiz aktualisiert.", "Заметка обновлена."},
    {"Saved memo %ld.", "メモ%ldを保存しました。", "已保存备注 %ld。", "已儲存備註 %ld。", "Nota %ld guardada.", "Nota %ld salva.", "Note %ld enregistrée.", "Notiz %ld gesichert.", "Заметка %ld сохранена."},
    {"Moved the memo to the Trash.", "メモをゴミ箱に移動しました。", "已将备注移到废纸篓。", "已將備註移到垃圾桶。", "Nota movida a la papelera.", "Nota movida para o Lixo.", "Note placée dans la corbeille.", "Notiz in den Papierkorb gelegt.", "Заметка перемещена в Корзину."},

    // 내보내기
    {"File encoding", "文字コード", "文件编码", "檔案編碼", "Codificación", "Codificação", "Encodage", "Kodierung", "Кодировка"},
    {"UTF-8 (Recommended)", "UTF-8（推奨）", "UTF-8（推荐）", "UTF-8（建議）", "UTF-8 (recomendado)", "UTF-8 (recomendado)", "UTF-8 (recommandé)", "UTF-8 (empfohlen)", "UTF-8 (рекомендуется)"},
    {"CP949 (Korean Windows)", "CP949（韓国語Windows）", "CP949（韩语 Windows）", "CP949（韓文 Windows）", "CP949 (Windows coreano)", "CP949 (Windows coreano)", "CP949 (Windows coréen)", "CP949 (Windows Koreanisch)", "CP949 (корейская Windows)"},
    {"Export AI Request (%ld)", "AIへの依頼文を書き出す（%ld件）", "导出 AI 请求（%ld）", "匯出 AI 請求（%ld）", "Exportar solicitud para IA (%ld)", "Exportar pedido para IA (%ld)", "Exporter la demande IA (%ld)", "KI-Anfrage exportieren (%ld)", "Экспорт запроса для ИИ (%ld)"},
    {"Could not export", "書き出せませんでした", "无法导出", "無法匯出", "No se pudo exportar", "Não foi possível exportar", "Exportation impossible", "Export fehlgeschlagen", "Не удалось экспортировать"},
    {"Request copied. Paste it to your AI.",
     "依頼文をコピーしました。AIに貼り付けてください。", "请求已拷贝。请粘贴给 AI。", "請求已拷貝。請貼給 AI。", "Solicitud copiada. Pégala en tu IA.",
     "Pedido copiado. Cole-o na sua IA.", "Demande copiée. Collez-la dans votre IA.", "Anfrage kopiert. Füge sie in deine KI ein.",
     "Запрос скопирован. Вставьте его в чат с ИИ."},
    {"Some characters cannot be saved as %@.",
     "%@では保存できない文字があります。", "有些字符无法以 %@ 保存。", "有些字元無法以 %@ 儲存。", "Algunos caracteres no se pueden guardar como %@.",
     "Alguns caracteres não podem ser salvos como %@.", "Certains caractères ne peuvent pas être enregistrés en %@.",
     "Einige Zeichen können nicht als %@ gesichert werden.", "Некоторые символы нельзя сохранить в %@."},
    {"Export as UTF-8 this time?", "今回だけUTF-8で書き出しますか？", "这次以 UTF-8 导出吗？", "這次以 UTF-8 匯出嗎？", "¿Exportar como UTF-8 esta vez?", "Exportar como UTF-8 desta vez?", "Exporter en UTF-8 cette fois-ci ?", "Diesmal als UTF-8 exportieren?", "Экспортировать в UTF-8 на этот раз?"},
    {"Export as UTF-8", "UTF-8で書き出す", "以 UTF-8 导出", "以 UTF-8 匯出", "Exportar como UTF-8", "Exportar como UTF-8", "Exporter en UTF-8", "Als UTF-8 exportieren", "Экспорт в UTF-8"},

    // AI 요청문
    {"HTML game change request", "HTMLゲームの変更依頼", "HTML 游戏修改请求", "HTML 遊戲修改請求", "Solicitud de cambios en un juego HTML", "Pedido de alteração de jogo HTML", "Demande de modification d’un jeu HTML", "Änderungsanfrage für ein HTML-Spiel", "Запрос на изменение HTML-игры"},
    {"Game folder", "ゲームのフォルダ", "游戏文件夹", "遊戲檔案夾", "Carpeta del juego", "Pasta do jogo", "Dossier du jeu", "Spielordner", "Папка игры"},
    {"Entry file", "開始ファイル", "起始文件", "起始檔案", "Archivo inicial", "Arquivo inicial", "Fichier de départ", "Startdatei", "Начальный файл"},
    {"Change only what the memos below describe and leave all other behavior and design as is. "
     "Each memo was written with the game paused on a specific frame; the red circle in the screenshot marks the clicked point. "
     "When finished, summarize the changed files and edits for each memo number.",
     "以下のメモに書かれた内容だけを変更し、それ以外の動作とデザインはそのままにしてください。"
     "各メモは特定のフレームでゲームを停止して書いたもので、スクリーンショットの赤い丸がクリックした位置です。"
     "終わったら、変更したファイルと内容をメモ番号ごとにまとめてください。",
     "只修改以下备注中描述的内容，其他行为和设计保持不变。"
     "每条备注都是在游戏暂停于特定帧时写下的，截图中的红圈表示点按的位置。"
     "完成后，请按备注编号总结修改的文件和内容。",
     "只修改以下備註中描述的內容，其他行為和設計保持不變。"
     "每則備註都是在遊戲暫停於特定影格時寫下的，截圖中的紅圈表示點按的位置。"
     "完成後，請依備註編號總結修改的檔案和內容。",
     "Cambia solo lo que describen las notas siguientes y deja igual el resto del comportamiento y del diseño. "
     "Cada nota se escribió con el juego en pausa en un fotograma concreto; el círculo rojo de la captura marca el punto donde se hizo clic. "
     "Al terminar, resume los archivos modificados y los cambios por número de nota.",
     "Altere somente o que as notas abaixo descrevem e mantenha todo o restante do comportamento e do design. "
     "Cada nota foi escrita com o jogo pausado em um quadro específico; o círculo vermelho na captura marca o ponto clicado. "
     "Ao terminar, resuma os arquivos alterados e as mudanças por número de nota.",
     "Modifiez uniquement ce que décrivent les notes ci-dessous et laissez le reste du comportement et du design inchangé. "
     "Chaque note a été écrite avec le jeu en pause sur une image précise ; le cercle rouge de la capture indique le point cliqué. "
     "Une fois terminé, résumez les fichiers modifiés et les changements pour chaque numéro de note.",
     "Ändere nur, was die folgenden Notizen beschreiben, und lass das übrige Verhalten und Design unverändert. "
     "Jede Notiz wurde geschrieben, während das Spiel auf einem bestimmten Frame pausiert war; der rote Kreis im Bildschirmfoto markiert die angeklickte Stelle. "
     "Fasse am Ende die geänderten Dateien und Änderungen nach Notiznummer zusammen.",
     "Измените только то, что описано в заметках ниже, а остальное поведение и дизайн оставьте без изменений. "
     "Каждая заметка сделана, когда игра стояла на паузе на определённом кадре; красный круг на снимке отмечает место нажатия. "
     "В конце перечислите изменённые файлы и правки по номерам заметок."},
    {"Memo", "メモ", "备注", "備註", "Nota", "Nota", "Note", "Notiz", "Заметка"},
    {"Clicked point", "クリックした位置", "点按位置", "點按位置", "Punto del clic", "Ponto clicado", "Point cliqué", "Angeklickte Stelle", "Место нажатия"},
    {"game view size", "ゲーム画面のサイズ", "游戏画面大小", "遊戲畫面大小", "tamaño de la vista del juego", "tamanho da tela do jogo", "taille de la vue du jeu", "Größe der Spielansicht", "размер экрана игры"},
    {"Target: whole screen", "対象: 画面全体", "目标：整个画面", "目標：整個畫面", "Objetivo: toda la pantalla", "Alvo: tela inteira", "Cible : tout l’écran", "Ziel: ganzer Bildschirm", "Цель: весь экран"},
    {"Target element", "対象の要素", "目标元素", "目標元素", "Elemento seleccionado", "Elemento selecionado", "Élément ciblé", "Zielelement", "Выбранный элемент"},
    {"Point in the canvas", "Canvas内の座標", "Canvas 内的坐标", "Canvas 內的座標", "Punto en el canvas", "Ponto no canvas", "Point dans le canvas", "Punkt im Canvas", "Точка на canvas"},
    {"canvas size", "Canvasのサイズ", "Canvas 大小", "Canvas 大小", "tamaño del canvas", "tamanho do canvas", "taille du canvas", "Canvas-Größe", "размер canvas"},
    {"Element text", "要素の文字", "元素文字", "元素文字", "Texto del elemento", "Texto do elemento", "Texte de l’élément", "Text des Elements", "Текст элемента"},
    {"Computed styles", "適用されたスタイル", "应用的样式", "套用的樣式", "Estilos aplicados", "Estilos aplicados", "Styles appliqués", "Angewendete Stile", "Применённые стили"},
    {"Screenshot", "スクリーンショット", "截图", "截圖", "Captura de pantalla", "Captura de tela", "Capture d’écran", "Bildschirmfoto", "Снимок экрана"},
};

/* Fixed viewer messages only. User filenames, paths and keys are never translated. */
(function (global) {
  "use strict";
  const languages = ["zh-CN", "zh-TW", "en", "ru", "es", "ja", "ar"];
  // Columns: source (zh-CN), zh-TW, en, ru, es, ja, ar.
  const rows = [
    ["桌面直播", "桌面直播", "Desktop live", "Трансляция рабочего стола", "Escritorio en directo", "デスクトップ配信", "بث سطح المكتب"],
    ["正在连接…", "正在連線…", "Connecting…", "Подключение…", "Conectando…", "接続中…", "جارٍ الاتصال…"],
    ["桌面直播画面", "桌面直播畫面", "Live desktop video", "Видео рабочего стола", "Vídeo del escritorio en directo", "デスクトップの配信映像", "فيديو سطح المكتب المباشر"],
    ["当前浏览器无法绘制直播画面。", "目前瀏覽器無法繪製直播畫面。", "This browser cannot render the live view.", "Этот браузер не может отобразить трансляцию.", "Este navegador no puede mostrar la transmisión.", "このブラウザーでは配信映像を描画できません。", "لا يستطيع هذا المتصفح عرض البث."],
    ["当前浏览器不支持全屏。", "目前瀏覽器不支援全螢幕。", "This browser does not support fullscreen.", "Этот браузер не поддерживает полноэкранный режим.", "Este navegador no admite pantalla completa.", "このブラウザーは全画面表示に対応していません。", "هذا المتصفح لا يدعم ملء الشاشة."],
    ["请让对方在软件中开启“IM 文件共享”", "請讓對方在軟體中開啟「IM 檔案共享」", "Ask the host to enable “IM & file sharing” in the app.", "Попросите владельца включить «IM и обмен файлами» в приложении.", "Pide al anfitrión que active «IM y archivos compartidos» en la aplicación.", "配信元にアプリで「IM ファイル共有」を有効にしてもらってください。", "اطلب من المضيف تفعيل «IM ومشاركة الملفات» في التطبيق."],
    ["直播工具", "直播工具", "Live tools", "Инструменты трансляции", "Herramientas de transmisión", "配信ツール", "أدوات البث"],
    ["打开直播工具", "開啟直播工具", "Open live tools", "Открыть инструменты трансляции", "Abrir herramientas de transmisión", "配信ツールを開く", "فتح أدوات البث"],
    ["直播工具 · 可拖动", "直播工具 · 可拖曳", "Live tools · drag to move", "Инструменты трансляции · можно перетащить", "Herramientas de transmisión · arrastrar para mover", "配信ツール · ドラッグで移動", "أدوات البث · اسحب للتحريك"],
    ["仅观看", "僅觀看", "View only", "Только просмотр", "Solo visualización", "視聴のみ", "مشاهدة فقط"],
    ["重新连接", "重新連線", "Reconnect", "Подключиться снова", "Volver a conectar", "再接続", "إعادة الاتصال"],
    ["开始观看", "開始觀看", "Start watching", "Начать просмотр", "Empezar a ver", "視聴を開始", "بدء المشاهدة"],
    ["点击“开始观看”继续观看。", "點選「開始觀看」繼續觀看。", "Select “Start watching” to continue.", "Нажмите «Начать просмотр», чтобы продолжить.", "Pulsa «Empezar a ver» para continuar.", "「視聴を開始」を押して続行してください。", "اختر «بدء المشاهدة» للمتابعة."],
    ["控制桌面", "控制桌面", "Control desktop", "Управлять рабочим столом", "Controlar escritorio", "デスクトップを操作", "التحكم بسطح المكتب"],
    ["输入 / 粘贴文字", "輸入 / 貼上文字", "Type / paste text", "Ввести / вставить текст", "Escribir / pegar texto", "文字を入力 / 貼り付け", "كتابة / لصق نص"],
    ["粘贴文件", "貼上檔案", "Paste files", "Вставить файлы", "Pegar archivos", "ファイルを貼り付け", "لصق ملفات"],
    ["IM 文件传输", "IM 檔案傳輸", "IM file transfer", "Передача файлов IM", "Transferencia de archivos IM", "IM ファイル転送", "نقل ملفات IM"],
    ["进入全屏", "進入全螢幕", "Enter fullscreen", "Полноэкранный режим", "Entrar en pantalla completa", "全画面表示", "ملء الشاشة"],
    ["发送到远程电脑的文字", "傳送至遠端電腦的文字", "Text to send to the remote computer", "Текст для отправки на удалённый компьютер", "Texto para enviar al equipo remoto", "リモート PC に送信する文字", "النص المراد إرساله إلى الكمبيوتر البعيد"],
    ["输入或长按粘贴文字", "輸入或長按貼上文字", "Type or long-press to paste text", "Введите текст или удерживайте для вставки", "Escribe o mantén pulsado para pegar texto", "文字を入力、または長押しで貼り付け", "اكتب أو اضغط مطولاً للصق النص"],
    ["发送", "傳送", "Send", "Отправить", "Enviar", "送信", "إرسال"],
    ["取消", "取消", "Cancel", "Отмена", "Cancelar", "キャンセル", "إلغاء"],
    ["正在接收画面…", "正在接收畫面…", "Receiving video…", "Получение видео…", "Recibiendo vídeo…", "映像を受信中…", "جارٍ استقبال الفيديو…"],
    ["连接中断，正在重新连接…", "連線中斷，正在重新連線…", "Connection lost. Reconnecting…", "Соединение прервано. Повторное подключение…", "Conexión interrumpida. Reconectando…", "接続が切れました。再接続中…", "انقطع الاتصال. جارٍ إعادة الاتصال…"],
    ["直播画面停止更新，正在重新连接…", "直播畫面停止更新，正在重新連線…", "Video stopped updating. Reconnecting…", "Видео перестало обновляться. Повторное подключение…", "El vídeo dejó de actualizarse. Reconectando…", "映像の更新が止まりました。再接続中…", "توقفت الصورة عن التحديث. جارٍ إعادة الاتصال…"],
    ["点击画面的播放按钮开始观看。", "點選畫面的播放按鈕開始觀看。", "Press the video's play button to start watching.", "Нажмите кнопку воспроизведения на видео для просмотра.", "Pulsa el botón de reproducción del vídeo para empezar.", "映像の再生ボタンを押すと視聴を開始します。", "اضغط زر تشغيل الفيديو لبدء المشاهدة."],
    ["直播中", "直播中", "Live", "В эфире", "En directo", "配信中", "بث مباشر"],
    ["退出全屏", "離開全螢幕", "Exit fullscreen", "Выйти из полноэкранного режима", "Salir de pantalla completa", "全画面表示を終了", "إنهاء ملء الشاشة"],
    ["暂时无法切换全屏，请重试。", "暫時無法切換全螢幕，請重試。", "Unable to switch fullscreen. Please try again.", "Не удалось переключить полноэкранный режим. Повторите попытку.", "No se pudo cambiar el modo de pantalla completa. Inténtalo de nuevo.", "全画面表示を切り替えられません。もう一度お試しください。", "تعذر تبديل وضع ملء الشاشة. حاول مجددًا."],
    ["关闭", "關閉", "Close", "Закрыть", "Cerrar", "閉じる", "إغلاق"],
    ["已保存到 {target}：{name}", "已儲存至 {target}：{name}", "Saved to {target}: {name}", "Сохранено в {target}: {name}", "Guardado en {target}: {name}", "{target} に保存しました：{name}", "تم الحفظ في {target}: {name}"],
    ["{name} · {percent}% → {target}", "{name} · {percent}% → {target}", "{name} · {percent}% → {target}", "{name} · {percent}% → {target}", "{name} · {percent}% → {target}", "{name} · {percent}% → {target}", "{name} · {percent}% → {target}"],
    ["正在连接控制服务", "正在連線控制服務", "Connecting to control service", "Подключение к службе управления", "Conectando al servicio de control", "操作サービスに接続中", "جارٍ الاتصال بخدمة التحكم"],
    ["无法操作，请重新连接控制", "無法操作，請重新連線控制", "Control unavailable. Please reconnect", "Управление недоступно. Подключитесь снова", "Control no disponible. Vuelve a conectar", "操作できません。操作接続をやり直してください", "التحكم غير متاح. أعد الاتصال"],
    ["控制连接已断开，刷新页面可重连", "控制連線已中斷，重新整理頁面可重連", "Control disconnected. Refresh the page to reconnect", "Соединение управления прервано. Обновите страницу", "Control desconectado. Actualiza la página para reconectar", "操作接続が切れました。ページを再読み込みしてください", "انقطع اتصال التحكم. حدّث الصفحة لإعادة الاتصال"],
    ["控制连接已断开", "控制連線已中斷", "Control disconnected", "Соединение управления прервано", "Control desconectado", "操作接続が切れました", "انقطع اتصال التحكم"],
    ["控制桌面：开", "控制桌面：開", "Desktop control: on", "Управление рабочим столом: вкл.", "Control del escritorio: activado", "デスクトップ操作：オン", "التحكم بسطح المكتب: مفعّل"],
    ["其他设备控制中", "其他裝置控制中", "Another device is in control", "Управление с другого устройства", "Otro dispositivo tiene el control", "別の端末が操作中", "جهاز آخر يتحكم الآن"],
    ["控制桌面：关", "控制桌面：關", "Desktop control: off", "Управление рабочим столом: выкл.", "Control del escritorio: desactivado", "デスクトップ操作：オフ", "التحكم بسطح المكتب: متوقف"],
    ["控制当前直播区域", "控制目前直播區域", "Control the current live area", "Управлять текущей областью трансляции", "Controlar el área transmitida", "現在の配信範囲を操作", "التحكم بمنطقة البث الحالية"],
    ["请在本机直播设置中启用“允许网页控制”", "請在本機直播設定中啟用「允許網頁控制」", "Enable “Allow web control” in the host's live settings", "Включите «Разрешить управление через браузер» в настройках трансляции на компьютере", "Activa «Permitir control web» en los ajustes de transmisión del equipo", "配信元 PC の配信設定で「ブラウザー操作を許可」を有効にしてください", "فعّل «السماح بالتحكم عبر الويب» في إعدادات البث على الكمبيوتر المضيف"],
    ["打开 IM 文件传输", "開啟 IM 檔案傳輸", "Open IM file transfer", "Открыть передачу файлов IM", "Abrir transferencia de archivos IM", "IM ファイル転送を開く", "فتح نقل ملفات IM"],
    ["电脑尚未开启 IM 文件共享", "電腦尚未開啟 IM 檔案共享", "IM file sharing is not running on the computer", "Обмен файлами IM на компьютере не запущен", "El equipo no tiene activo el uso compartido de archivos IM", "PC で IM ファイル共有が開始されていません", "مشاركة ملفات IM غير مشغّلة على الكمبيوتر"],
    ["正在控制 · 点击画面操作", "正在控制 · 點選畫面操作", "In control · click the video to interact", "Управление включено · нажмите на видео", "Control activo · pulsa el vídeo para interactuar", "操作中 · 映像をクリックして操作", "التحكم مفعّل · انقر الفيديو للتفاعل"],
    ["可申请控制", "可申請控制", "Control available", "Управление доступно", "Control disponible", "操作を開始できます", "التحكم متاح"],
    ["选择文件或在画面上粘贴文件", "選擇檔案或在畫面上貼上檔案", "Choose files or paste files on the video", "Выберите файлы или вставьте их на видео", "Elige archivos o pégalos sobre el vídeo", "ファイルを選択、または映像上で貼り付け", "اختر ملفات أو الصقها فوق الفيديو"],
    ["请先在电脑端开启“允许粘贴文件”", "請先在電腦端開啟「允許貼上檔案」", "Enable “Allow file paste” on the computer first", "Сначала включите «Разрешить вставку файлов» на компьютере", "Activa primero «Permitir pegar archivos» en el equipo", "先に PC 側で「ファイル貼り付けを許可」を有効にしてください", "فعّل أولاً «السماح بلصق الملفات» على الكمبيوتر"],
    ["请开启网页反控，并在电脑端允许粘贴文件", "請開啟網頁反控，並在電腦端允許貼上檔案", "Enable web control and allow file paste on the computer", "Включите управление через браузер и разрешите вставку файлов на компьютере", "Activa el control web y permite pegar archivos en el equipo", "ブラウザー操作を有効にし、PC 側でファイル貼り付けを許可してください", "فعّل التحكم عبر الويب واسمح بلصق الملفات على الكمبيوتر"],
    ["粘贴权限或反控已关闭，传输已停止", "貼上權限或反控已關閉，傳輸已停止", "File paste or control was disabled. Transfer stopped", "Вставка файлов или управление отключены. Передача остановлена", "Se desactivó el permiso de pegado o el control. Transferencia detenida", "貼り付け権限または操作が無効になったため、転送を停止しました", "تم تعطيل اللصق أو التحكم. توقف النقل"],
    ["已取消传输", "已取消傳輸", "Transfer cancelled", "Передача отменена", "Transferencia cancelada", "転送をキャンセルしました", "تم إلغاء النقل"],
    ["连接中断，文件未确认传输完成", "連線中斷，檔案尚未確認傳輸完成", "Connection lost. File completion was not confirmed", "Соединение прервано. Завершение передачи файла не подтверждено", "Conexión interrumpida. No se confirmó la transferencia completa", "接続が切れました。ファイル転送の完了は未確認です", "انقطع الاتصال. لم يتم تأكيد اكتمال نقل الملف"],
    ["传输超时，请重新选择文件", "傳輸逾時，請重新選擇檔案", "Transfer timed out. Please select the files again", "Время передачи истекло. Выберите файлы снова", "La transferencia agotó el tiempo. Vuelve a elegir los archivos", "転送がタイムアウトしました。ファイルを選び直してください", "انتهت مهلة النقل. اختر الملفات مجددًا"],
    ["请等待当前文件传输结束", "請等待目前檔案傳輸結束", "Please wait for the current transfer to finish", "Дождитесь завершения текущей передачи", "Espera a que termine la transferencia actual", "現在の転送が完了するまでお待ちください", "انتظر اكتمال النقل الحالي"],
    ["一次最多选择 16 个文件", "一次最多選擇 16 個檔案", "Select up to 16 files at a time", "За один раз можно выбрать не более 16 файлов", "Selecciona un máximo de 16 archivos a la vez", "一度に選択できるファイルは 16 個までです", "يمكن اختيار 16 ملفًا كحد أقصى في المرة الواحدة"],
    ["单个文件不能超过 100 MiB", "單一檔案不能超過 100 MiB", "Each file must be 100 MiB or smaller", "Размер каждого файла не должен превышать 100 MiB", "Cada archivo debe ocupar como máximo 100 MiB", "ファイルサイズの上限は 100 MiB です", "يجب ألا يتجاوز حجم الملف الواحد 100 MiB"],
    ["文件名不受支持，请重命名后再试", "檔案名稱不受支援，請重新命名後再試", "Unsupported filename. Rename the file and try again", "Недопустимое имя файла. Переименуйте файл и повторите попытку", "Nombre de archivo no compatible. Cámbialo e inténtalo de nuevo", "このファイル名は使用できません。名前を変更して再試行してください", "اسم الملف غير مدعوم. أعد تسميته وحاول مجددًا"],
    ["请先在远程电脑打开目标文件夹或点击桌面", "請先在遠端電腦開啟目標資料夾或點選桌面", "Open the destination folder or click the desktop on the remote computer first", "Сначала откройте целевую папку или нажмите на рабочий стол удалённого компьютера", "Abre primero la carpeta de destino o pulsa el escritorio del equipo remoto", "先にリモート PC で保存先フォルダーを開くか、デスクトップをクリックしてください", "افتح مجلد الوجهة أو انقر سطح المكتب على الكمبيوتر البعيد أولاً"],
    ["远程目标目录已改变，请重新粘贴", "遠端目標目錄已變更，請重新貼上", "The remote destination changed. Please paste again", "Целевая папка изменилась. Вставьте файлы снова", "El destino remoto cambió. Vuelve a pegar", "リモートの保存先が変わりました。もう一度貼り付けてください", "تغيرت الوجهة البعيدة. الصق مجددًا"],
    ["目标中已存在同名文件，请重命名后再试", "目標中已存在同名檔案，請重新命名後再試", "A file with that name already exists. Rename and try again", "Файл с таким именем уже существует. Переименуйте и повторите попытку", "Ya existe un archivo con ese nombre. Cámbialo e inténtalo de nuevo", "同名のファイルが存在します。名前を変更して再試行してください", "يوجد ملف بالاسم نفسه. أعد تسميته وحاول مجددًا"],
    ["文件传输失败，请重试", "檔案傳輸失敗，請重試", "File transfer failed. Please try again", "Не удалось передать файл. Повторите попытку", "Error al transferir el archivo. Inténtalo de nuevo", "ファイル転送に失敗しました。もう一度お試しください", "فشل نقل الملف. حاول مجددًا"],
    ["收起直播工具", "收合直播工具", "Collapse live tools", "Свернуть инструменты трансляции", "Ocultar herramientas de transmisión", "配信ツールを閉じる", "طي أدوات البث"],
    ["观看地址无效，请重新复制直播地址。", "觀看網址無效，請重新複製直播網址。", "Invalid viewing link. Copy the live link again.", "Недействительная ссылка просмотра. Скопируйте ссылку трансляции снова.", "Enlace de visualización no válido. Copia de nuevo el enlace de transmisión.", "視聴 URL が無効です。配信 URL をコピーし直してください。", "رابط المشاهدة غير صالح. انسخ رابط البث مجددًا."],
    ["直播服务未返回观看会话，请重新连接。", "直播服務未傳回觀看工作階段，請重新連線。", "The live service did not return a viewing session. Please reconnect.", "Служба трансляции не вернула сеанс просмотра. Подключитесь снова.", "El servicio no devolvió una sesión de visualización. Vuelve a conectar.", "配信サービスから視聴セッションが返されませんでした。再接続してください。", "لم تُرجع خدمة البث جلسة مشاهدة. أعد الاتصال."],
    ["直播服务返回的观看地址无效。", "直播服務傳回的觀看網址無效。", "The live service returned an invalid viewing link.", "Служба трансляции вернула недействительную ссылку просмотра.", "El servicio devolvió un enlace de visualización no válido.", "配信サービスから返された視聴 URL が無効です。", "أرجعت خدمة البث رابط مشاهدة غير صالح."],
    ["连接已取消。", "連線已取消。", "Connection cancelled.", "Подключение отменено.", "Conexión cancelada.", "接続をキャンセルしました。", "تم إلغاء الاتصال."],
    ["网络连接准备超时。", "網路連線準備逾時。", "Network connection setup timed out.", "Время подготовки сетевого подключения истекло.", "La preparación de la conexión agotó el tiempo.", "ネットワーク接続の準備がタイムアウトしました。", "انتهت مهلة إعداد اتصال الشبكة."],
    ["当前浏览器不支持直播播放。", "目前瀏覽器不支援直播播放。", "This browser does not support live playback.", "Этот браузер не поддерживает просмотр трансляции.", "Este navegador no admite la reproducción en directo.", "このブラウザーは配信の再生に対応していません。", "هذا المتصفح لا يدعم تشغيل البث المباشر."],
    ["连接中断。", "連線中斷。", "Connection lost.", "Соединение прервано.", "Conexión interrumpida.", "接続が切れました。", "انقطع الاتصال."],
    ["当前浏览器无法协商直播画面。", "目前瀏覽器無法協商直播畫面。", "This browser could not negotiate the live video connection.", "Браузеру не удалось согласовать видеосоединение трансляции.", "El navegador no pudo negociar la conexión de vídeo.", "このブラウザーでは配信映像の接続を確立できません。", "تعذر على المتصفح التفاوض على اتصال فيديو البث."],
    ["暂时无法加入，可能已达观看人数上限。", "暫時無法加入，可能已達觀看人數上限。", "Unable to join now. The viewer limit may have been reached.", "Сейчас подключиться нельзя. Возможно, достигнут лимит зрителей.", "No puedes unirte ahora. Puede haberse alcanzado el límite de espectadores.", "現在参加できません。視聴者数の上限に達した可能性があります。", "يتعذر الانضمام الآن. ربما تم بلوغ الحد الأقصى للمشاهدين."],
    ["直播已结束或观看地址已失效。", "直播已結束或觀看網址已失效。", "The live stream ended or the viewing link expired.", "Трансляция завершена или ссылка просмотра недействительна.", "La transmisión terminó o el enlace caducó.", "配信が終了したか、視聴 URL が無効になっています。", "انتهى البث أو انتهت صلاحية رابط المشاهدة."],
    ["直播已结束。", "直播已結束。", "The live stream has ended.", "Трансляция завершена.", "La transmisión ha terminado.", "配信は終了しました。", "انتهى البث المباشر."],
    ["观看人数已满，请稍后重试。", "觀看人數已滿，請稍後重試。", "The viewer limit has been reached. Try again later.", "Достигнут лимит зрителей. Повторите попытку позже.", "Se alcanzó el límite de espectadores. Inténtalo más tarde.", "視聴者数が上限に達しています。しばらくしてから再試行してください。", "تم بلوغ الحد الأقصى للمشاهدين. حاول لاحقًا."],
    ["直播服务暂时无法连接。", "直播服務暫時無法連線。", "The live service is temporarily unavailable.", "Служба трансляции временно недоступна.", "El servicio de transmisión no está disponible temporalmente.", "現在、配信サービスに接続できません。", "خدمة البث غير متاحة مؤقتًا."],
    ["直播服务返回了无法播放的画面信息。", "直播服務傳回了無法播放的畫面資訊。", "The live service returned invalid video information.", "Служба трансляции вернула непригодные для воспроизведения видеоданные.", "El servicio devolvió información de vídeo que no se puede reproducir.", "配信サービスから再生できない映像情報が返されました。", "أرجعت خدمة البث معلومات فيديو لا يمكن تشغيلها."],
    ["画面连接超时，请检查网络。", "畫面連線逾時，請檢查網路。", "Video connection timed out. Check your network.", "Время подключения видео истекло. Проверьте сеть.", "La conexión de vídeo agotó el tiempo. Comprueba la red.", "映像への接続がタイムアウトしました。ネットワークを確認してください。", "انتهت مهلة اتصال الفيديو. تحقق من الشبكة."],
    ["网络连接失败，请检查网络后重试。", "網路連線失敗，請檢查網路後重試。", "Network connection failed. Check your network and try again.", "Не удалось подключиться к сети. Проверьте сеть и повторите попытку.", "Error de conexión. Comprueba la red e inténtalo de nuevo.", "ネットワーク接続に失敗しました。接続を確認して再試行してください。", "فشل اتصال الشبكة. تحقق من الشبكة وحاول مجددًا."]
  ];
  const messages = new Map(rows.map(row => [row[0], row]));
  function supported(value) {
    return languages.find(code => code.toLowerCase() === String(value).toLowerCase());
  }
  function browserLocale(value) {
    const code = String(value || "").toLowerCase().replace(/_/g, "-");
    if (/^zh(?:-|$)/.test(code)) {
      if (/(?:^|-)(?:hant|tw|hk|mo)(?:-|$)/.test(code)) return "zh-TW";
      if (code === "zh" || /(?:^|-)(?:hans|cn|sg)(?:-|$)/.test(code)) return "zh-CN";
      return "en";
    }
    return supported(code.split("-")[0]) || "en";
  }
  let override;
  try { override = new URLSearchParams(global.location?.search || "").get("lang"); } catch {}
  const locale = override === null || override === undefined ? browserLocale(global.navigator?.language) : supported(override) || "en";
  const direction = locale === "ar" ? "rtl" : "ltr", column = languages.indexOf(locale);
  function t(source, values = {}) {
    const text = String(source), row = messages.get(text), translated = row ? row[column] : text;
    return translated.replace(/\{([A-Za-z_][A-Za-z0-9_]*)\}/g, (token, key) =>
      values != null && Object.prototype.hasOwnProperty.call(values, key) ? String(values[key]) : token);
  }
  function setDocumentLanguage(document) {
    if (!document?.documentElement) return;
    document.documentElement.lang = locale;
    document.documentElement.dir = direction;
  }
  function applyStatic(root = global.document) {
    if (!root) return;
    setDocumentLanguage(root.nodeType === 9 ? root : root.ownerDocument || global.document);
    const attributes = {"data-i18n-text": "text", "data-i18n-title": "title", "data-i18n-placeholder": "placeholder", "data-i18n-aria-label": "aria-label"};
    const selector = Object.keys(attributes).map(name => `[${name}]`).join(",");
    const elements = root.querySelectorAll ? Array.from(root.querySelectorAll(selector)) : [];
    if (root.matches?.(selector)) elements.unshift(root);
    for (const element of elements) {
      for (const [attribute, target] of Object.entries(attributes)) {
        if (!element.hasAttribute(attribute)) continue;
        const source = element.getAttribute(attribute);
        if (target === "text") {
          // Textarea textContent also changes its content/default value; never touch it.
          if (!["INPUT", "TEXTAREA"].includes(String(element.tagName || element.nodeName).toUpperCase())) element.textContent = t(source);
        } else element.setAttribute(target, t(source));
      }
    }
  }
  setDocumentLanguage(global.document);
  const api = Object.freeze({locale, direction, t, applyStatic});
  global.DesktopViewerI18n = api;
  if (typeof module !== "undefined" && module.exports) module.exports = api;
})(typeof window === "undefined" ? globalThis : window);

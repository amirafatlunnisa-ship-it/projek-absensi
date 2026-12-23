'use strict';

// Menyimpan status sesi yang sedang ditampilkan oleh halaman.
var currentSessionId = '';
var currentSessionTimeStatus = '';
var currentLatitude = '';
var currentLongitude = '';

// Mengirim permintaan CGI menggunakan XMLHttpRequest dan format teks biasa.
function sendRequest(method, url, data, callback) {
    var request = new XMLHttpRequest();
    var completed = false;

    function finishRequest(status, responseText) {
        if (completed) {
            return;
        }
        completed = true;
        callback(status, responseText);
    }

    request.onreadystatechange = function () {
        if (request.readyState === 4) {
            finishRequest(request.status, request.responseText);
        }
    };
    request.onerror = function () {
        finishRequest(0, 'Tidak dapat terhubung ke server CGI.');
    };
    request.ontimeout = function () {
        finishRequest(0, 'Permintaan ke server CGI melewati batas waktu.');
    };
    request.timeout = 15000;
    request.open(method, url, true);

    if (method === 'POST') {
        request.setRequestHeader('Content-Type', 'application/x-www-form-urlencoded');
        request.send(data);
    } else {
        request.send(null);
    }
}

// Menghapus seluruh isi elemen tanpa memasukkan HTML dari respons server.
function clearElement(element) {
    while (element.firstChild) {
        element.removeChild(element.firstChild);
    }
}

// Menampilkan pesan dan memberi warna sesuai hasil operasi.
function setMessage(element, text, messageType) {
    if (!element) {
        return;
    }
    element.textContent = text;
    element.className = 'message';
    if (messageType === 'error') {
        element.className = 'message is-error';
    } else if (messageType === 'success') {
        element.className = 'message is-success';
    }
}

// Mengubah respons CGI berbentuk STATUS|data menjadi bagian-bagian teks.
function responseParts(responseText) {
    var cleanText = responseText.replace(/^\s+|\s+$/g, '');
    return cleanText.split('|');
}

// Menyusun pasangan nama dan nilai agar aman dikirim sebagai form URL-encoded.
function encodeField(name, value) {
    return encodeURIComponent(name) + '=' + encodeURIComponent(value);
}

// Memastikan halaman hanya dibuka dengan role lokal yang sesuai.
function requireRole(expectedRole) {
    var storedRole = localStorage.getItem('absensi_role');
    var storedUsername = localStorage.getItem('absensi_username');

    if (storedRole !== expectedRole || !storedUsername) {
        window.location.href = 'index.html';
        return false;
    }
    return true;
}

// Menghapus informasi login lokal dan kembali ke halaman masuk.
function logout() {
    localStorage.removeItem('absensi_role');
    localStorage.removeItem('absensi_username');
    window.location.href = 'index.html';
}

// Mengosongkan isi tabel sebelum memuat data baru.
function showEmptyAttendance(text) {
    var body = document.getElementById('attendanceBody');
    var row;
    var cell;

    clearElement(body);
    row = document.createElement('tr');
    cell = document.createElement('td');
    cell.colSpan = 4;
    cell.className = 'table-empty';
    cell.textContent = text;
    row.appendChild(cell);
    body.appendChild(row);
    document.getElementById('attendanceCount').textContent = '0 user';
}

// Menambahkan satu detail sesi sebagai teks yang aman untuk ditampilkan.
function appendSessionDetail(container, labelText, valueText) {
    var detail = document.createElement('div');
    var label = document.createElement('span');
    var value = document.createElement('strong');

    detail.className = 'session-detail';
    label.textContent = labelText;
    value.textContent = valueText;
    detail.appendChild(label);
    detail.appendChild(value);
    container.appendChild(detail);
}

// Menampilkan informasi sesi pada kartu admin.
function renderAdminSession(parts) {
    var container = document.getElementById('activeSession');
    var badge = document.getElementById('sessionStatusBadge');
    var closeButton = document.getElementById('closeSessionButton');
    var details;
    var timeStatus;
    var badgeText;

    if (parts.length < 7) {
        currentSessionId = '';
        closeButton.disabled = true;
        badge.className = 'status-badge status-neutral';
        badge.textContent = 'Tidak diketahui';
        clearElement(container);
        container.textContent = 'Format informasi sesi tidak dikenali.';
        showEmptyAttendance('Tidak ada sesi aktif untuk ditampilkan.');
        return;
    }

    currentSessionId = parts[1];
    timeStatus = parts[6];
    clearElement(container);
    details = document.createElement('div');
    details.className = 'session-detail-grid';
    appendSessionDetail(details, 'Nama sesi', parts[2]);
    appendSessionDetail(details, 'Tanggal', parts[3]);
    appendSessionDetail(details, 'Jam mulai', parts[4]);
    appendSessionDetail(details, 'Jam selesai', parts[5]);
    container.appendChild(details);

    closeButton.disabled = false;
    badge.className = 'status-badge status-active';
    badgeText = 'Sesi aktif';
    if (timeStatus === 'BELUM_MULAI') {
        badgeText = 'Belum mulai';
    } else if (timeStatus === 'WAKTU_HABIS') {
        badgeText = 'Waktu absen habis';
    } else if (timeStatus === 'BOLEH_ABSEN') {
        badgeText = 'Absensi dibuka';
    }
    badge.textContent = badgeText;
    loadAttendance(currentSessionId);
}

// Membuat nilai koordinat menjadi tautan Google Maps jika koordinatnya valid.
function appendMapCoordinateLink(cell, coordinateText, latitudeText, longitudeText) {
    var coordinatePattern = /^-?[0-9]+(\.[0-9]+)?$/;
    var latitude;
    var longitude;
    var link;

    if (!coordinatePattern.test(latitudeText) || !coordinatePattern.test(longitudeText)) {
        cell.textContent = coordinateText;
        return;
    }

    latitude = parseFloat(latitudeText);
    longitude = parseFloat(longitudeText);
    if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
        cell.textContent = coordinateText;
        return;
    }

    link = document.createElement('a');
    link.className = 'map-coordinate-link';
    link.href = 'https://www.google.com/maps/search/?api=1&query=' +
        encodeURIComponent(latitudeText + ',' + longitudeText);
    link.target = '_blank';
    link.rel = 'noopener noreferrer';
    link.setAttribute('aria-label', 'Buka di Google Maps: ' + latitudeText + ', ' + longitudeText);
    link.textContent = coordinateText;
    cell.appendChild(link);
}

// Meminta status sesi aktif dan waktu absensi terbaru ke server.
function loadAdminSession() {
    var message = document.getElementById('activeSessionMessage');
    var badge = document.getElementById('sessionStatusBadge');
    var closeButton = document.getElementById('closeSessionButton');
    var container = document.getElementById('activeSession');

    setMessage(message, '', '');
    badge.className = 'status-badge status-neutral';
    badge.textContent = 'Memeriksa';

    sendRequest('GET', 'cgi-bin/cek_sesi.sh', null, function (status, responseText) {
        var parts;

        if (status !== 200) {
            currentSessionId = '';
            closeButton.disabled = true;
            badge.textContent = 'Gagal memuat';
            setMessage(message, responseText || 'Gagal memeriksa sesi.', 'error');
            showEmptyAttendance('Daftar absensi tidak dapat dimuat.');
            return;
        }

        parts = responseParts(responseText);
        if (parts[0] === 'AKTIF') {
            renderAdminSession(parts);
            return;
        }

        currentSessionId = '';
        closeButton.disabled = true;
        clearElement(container);
        if (parts[0] === 'TIDAK_AKTIF') {
            badge.textContent = 'Tidak ada sesi';
            if (parts.length > 1) {
                container.textContent = parts[1];
            } else {
                container.textContent = 'Tidak ada sesi aktif hari ini.';
            }
            showEmptyAttendance('Belum ada sesi aktif untuk ditampilkan.');
        } else {
            badge.textContent = 'Terjadi kesalahan';
            setMessage(message, responseText, 'error');
            showEmptyAttendance('Daftar absensi tidak dapat dimuat.');
        }
    });
}

// Mengambil dan menampilkan daftar absensi beserta koordinat GPS.
function loadAttendance(sessionId) {
    var body = document.getElementById('attendanceBody');
    var count = document.getElementById('attendanceCount');

    if (!sessionId) {
        showEmptyAttendance('Belum ada sesi aktif untuk ditampilkan.');
        return;
    }

    sendRequest('GET', 'cgi-bin/data_absen.sh?sesi_id=' + encodeURIComponent(sessionId), null,
        function (status, responseText) {
            var cleanText;
            var rows;
            var rowIndex;
            var fields;
            var tableRow;
            var cellIndex;
            var cell;

            if (status !== 200) {
                showEmptyAttendance('Gagal mengambil daftar absensi.');
                setMessage(
                    document.getElementById('activeSessionMessage'),
                    responseText || 'Gagal mengambil daftar absensi.',
                    'error'
                );
                return;
            }

            cleanText = responseText.replace(/^\s+|\s+$/g, '');
            if (cleanText === '') {
                showEmptyAttendance('Belum ada user yang absen pada sesi ini.');
                return;
            }
            if (cleanText.indexOf('ERROR|') === 0) {
                showEmptyAttendance('Daftar absensi tidak dapat dimuat.');
                setMessage(document.getElementById('activeSessionMessage'), cleanText, 'error');
                return;
            }

            rows = cleanText.replace(/\r/g, '').split('\n');
            clearElement(body);
            count.textContent = '0 user';

            for (rowIndex = 0; rowIndex < rows.length; rowIndex++) {
                if (rows[rowIndex] !== '') {
                    fields = rows[rowIndex].split('|');
                    if (fields.length !== 4) {
                        continue;
                    }

                    tableRow = document.createElement('tr');
                    for (cellIndex = 0; cellIndex < fields.length; cellIndex++) {
                        cell = document.createElement('td');
                        if (cellIndex === 2 || cellIndex === 3) {
                            appendMapCoordinateLink(cell, fields[cellIndex], fields[2], fields[3]);
                        } else {
                            cell.textContent = fields[cellIndex];
                        }
                        tableRow.appendChild(cell);
                    }
                    body.appendChild(tableRow);
                }
            }

            if (body.childNodes.length === 0) {
                showEmptyAttendance('Belum ada user yang absen pada sesi ini.');
            } else {
                count.textContent = body.childNodes.length + ' user';
            }
        }
    );
}

// Menangani formulir login dan mengarahkan pengguna sesuai role.
function initializeLoginPage() {
    var form = document.getElementById('loginForm');
    var message = document.getElementById('loginMessage');
    var storedRole = localStorage.getItem('absensi_role');
    var storedUsername = localStorage.getItem('absensi_username');

    if (storedUsername && storedRole === 'admin') {
        window.location.href = 'admin.html';
        return;
    } else if (storedUsername && storedRole === 'user') {
        window.location.href = 'user.html';
        return;
    }

    form.addEventListener('submit', function (event) {
        var username = document.getElementById('username').value.replace(/^\s+|\s+$/g, '');
        var password = document.getElementById('password').value;
        var data;

        event.preventDefault();
        if (username === '' || password === '') {
            setMessage(message, 'Username dan password wajib diisi.', 'error');
            return;
        }

        data = encodeField('username', username) + '&' + encodeField('password', password);
        setMessage(message, 'Memeriksa akun...', '');

        sendRequest('POST', 'cgi-bin/login.sh', data, function (status, responseText) {
            var parts;

            if (status !== 200) {
                setMessage(message, responseText || 'Tidak dapat menghubungi server login.', 'error');
                return;
            }

            parts = responseParts(responseText);
            if (parts[0] === 'OK' && (parts[1] === 'admin' || parts[1] === 'user')) {
                localStorage.setItem('absensi_username', username);
                localStorage.setItem('absensi_role', parts[1]);
                if (parts[1] === 'admin') {
                    window.location.href = 'admin.html';
                } else {
                    window.location.href = 'user.html';
                }
            } else if (parts[0] === 'ERROR') {
                setMessage(message, parts.slice(1).join('|'), 'error');
            } else {
                setMessage(message, 'Respons login tidak dikenali.', 'error');
            }
        });
    });
}

// Mendaftarkan akun baru tanpa menerima pilihan role dari browser.
function initializeRegistrationPage() {
    var form = document.getElementById('registerForm');
    var message = document.getElementById('registerMessage');

    form.addEventListener('submit', function (event) {
        var username = document.getElementById('registerUsername').value.replace(/^\s+|\s+$/g, '');
        var password = document.getElementById('registerPassword').value;
        var passwordConfirm = document.getElementById('registerPasswordConfirm').value;
        var data;

        event.preventDefault();
        if (username === '' || password === '' || passwordConfirm === '') {
            setMessage(message, 'Semua kolom wajib diisi.', 'error');
            return;
        }
        if (password !== passwordConfirm) {
            setMessage(message, 'Konfirmasi password tidak cocok.', 'error');
            return;
        }

        data = encodeField('username', username) + '&' + encodeField('password', password);
        setMessage(message, 'Mengirim pendaftaran...', '');
        sendRequest('POST', 'cgi-bin/register.sh', data, function (status, responseText) {
            var parts;

            if (status !== 200) {
                setMessage(message, responseText || 'Tidak dapat menghubungi server pendaftaran.', 'error');
                return;
            }

            parts = responseParts(responseText);
            if (parts[0] === 'OK') {
                setMessage(message, parts.slice(1).join('|'), 'success');
                form.reset();
            } else if (parts[0] === 'ERROR') {
                setMessage(message, parts.slice(1).join('|'), 'error');
            } else {
                setMessage(message, 'Respons pendaftaran tidak dikenali.', 'error');
            }
        });
    });
}

// Memperbarui tanggal yang terlihat di halaman admin.
function updateAdminDate() {
    var dateElement = document.getElementById('currentDate');
    var today = new Date();
    var month = today.getMonth() + 1;
    var day = today.getDate();
    var monthText = '' + month;
    var dayText = '' + day;

    if (month < 10) {
        monthText = '0' + month;
    }
    if (day < 10) {
        dayText = '0' + day;
    }

    dateElement.textContent = today.getFullYear() + '-' + monthText + '-' + dayText;
}

// Mengirim permintaan untuk membuka sesi baru.
function initializeSessionForm() {
    var form = document.getElementById('sessionForm');
    var message = document.getElementById('sessionMessage');

    form.addEventListener('submit', function (event) {
        var sessionName = document.getElementById('nama_sesi').value;
        var startTime = document.getElementById('jam_mulai').value;
        var endTime = document.getElementById('jam_selesai').value;
        var data;

        event.preventDefault();
        if (sessionName.replace(/^\s+|\s+$/g, '') === '' || startTime === '' || endTime === '') {
            setMessage(message, 'Nama sesi dan kedua batas waktu wajib diisi.', 'error');
            return;
        }

        data = encodeField('nama_sesi', sessionName) +
            '&' + encodeField('jam_mulai', startTime) +
            '&' + encodeField('jam_selesai', endTime);
        setMessage(message, 'Membuka sesi...', '');

        sendRequest('POST', 'cgi-bin/buka_sesi.sh', data, function (status, responseText) {
            var parts;

            if (status !== 200) {
                setMessage(message, responseText || 'Tidak dapat menghubungi server sesi.', 'error');
                return;
            }

            parts = responseParts(responseText);
            if (parts[0] === 'OK') {
                setMessage(message, parts.slice(1).join('|'), 'success');
                form.reset();
                loadAdminSession();
            } else {
                setMessage(message, parts.slice(1).join('|') || responseText, 'error');
            }
        });
    });
}

// Menutup sesi aktif melalui endpoint CGI.
function initializeCloseSessionButton() {
    var button = document.getElementById('closeSessionButton');
    var message = document.getElementById('activeSessionMessage');

    button.addEventListener('click', function () {
        button.disabled = true;
        setMessage(message, 'Menutup sesi...', '');

        sendRequest('POST', 'cgi-bin/tutup_sesi.sh', '', function (status, responseText) {
            var parts;

            if (status !== 200) {
                button.disabled = false;
                setMessage(message, responseText || 'Tidak dapat menutup sesi.', 'error');
                return;
            }

            parts = responseParts(responseText);
            if (parts[0] === 'OK') {
                setMessage(message, parts.slice(1).join('|'), 'success');
                loadAdminSession();
            } else {
                button.disabled = false;
                setMessage(message, parts.slice(1).join('|') || responseText, 'error');
            }
        });
    });
}

// Membuat baris daftar akun pending dengan elemen teks yang aman.
function createPendingUserRow(userId, username) {
    var row = document.createElement('div');
    var userInfo = document.createElement('div');
    var name = document.createElement('strong');
    var status = document.createElement('span');
    var button = document.createElement('button');

    row.className = 'pending-user-row';
    userInfo.className = 'pending-user-info';
    name.textContent = username;
    status.textContent = 'Menunggu persetujuan';
    button.className = 'button button-primary';
    button.type = 'button';
    button.textContent = 'Aktifkan akun';
    button.addEventListener('click', function () {
        approvePendingUser(userId, username);
    });

    userInfo.appendChild(name);
    userInfo.appendChild(status);
    row.appendChild(userInfo);
    row.appendChild(button);
    return row;
}

// Memuat daftar akun yang masih menunggu persetujuan admin.
function loadPendingUsers() {
    var container = document.getElementById('pendingUsersList');
    var message = document.getElementById('pendingUsersMessage');

    clearElement(container);
    container.textContent = 'Memuat daftar pendaftar...';

    sendRequest('GET', 'cgi-bin/pending_users.sh', null, function (httpStatus, responseText) {
        var cleanText;
        var rows;
        var rowIndex;
        var fields;

        if (httpStatus !== 200) {
            container.textContent = 'Daftar pendaftar gagal dimuat.';
            setMessage(message, responseText || 'Tidak dapat menghubungi server.', 'error');
            return;
        }

        cleanText = responseText.replace(/^\s+|\s+$/g, '');
        if (cleanText.indexOf('ERROR|') === 0) {
            container.textContent = 'Daftar pendaftar gagal dimuat.';
            setMessage(message, cleanText, 'error');
            return;
        }
        if (cleanText === '') {
            container.textContent = 'Tidak ada akun yang menunggu persetujuan.';
            return;
        }

        clearElement(container);
        rows = cleanText.replace(/\r/g, '').split('\n');
        for (rowIndex = 0; rowIndex < rows.length; rowIndex++) {
            if (rows[rowIndex] !== '') {
                fields = rows[rowIndex].split('|');
                if (fields.length === 2) {
                    container.appendChild(createPendingUserRow(fields[0], fields[1]));
                }
            }
        }
        if (container.childNodes.length === 0) {
            container.textContent = 'Tidak ada akun yang menunggu persetujuan.';
        }
    });
}

// Mengaktifkan akun setelah admin memasukkan ulang passwordnya.
function approvePendingUser(userId, username) {
    var adminUsername = localStorage.getItem('absensi_username');
    var passwordField = document.getElementById('approvalAdminPassword');
    var adminPassword = passwordField.value;
    var message = document.getElementById('pendingUsersMessage');
    var data;

    if (adminPassword === '') {
        setMessage(message, 'Password admin diperlukan untuk menyetujui akun.', 'error');
        passwordField.focus();
        return;
    }

    data = encodeField('user_id', userId) +
        '&' + encodeField('admin_username', adminUsername) +
        '&' + encodeField('admin_password', adminPassword);
    passwordField.value = '';
    setMessage(message, 'Memverifikasi admin dan mengaktifkan akun...', '');

    sendRequest('POST', 'cgi-bin/approve_user.sh', data, function (httpStatus, responseText) {
        var parts;

        if (httpStatus !== 200) {
            setMessage(message, responseText || 'Tidak dapat menghubungi server persetujuan.', 'error');
            return;
        }

        parts = responseParts(responseText);
        if (parts[0] === 'OK') {
            setMessage(message, parts.slice(1).join('|'), 'success');
            loadPendingUsers();
        } else if (parts[0] === 'ERROR') {
            setMessage(message, parts.slice(1).join('|'), 'error');
        } else {
            setMessage(message, 'Respons persetujuan tidak dikenali.', 'error');
        }
    });
}

// Mengaktifkan tombol dan data yang tersedia pada halaman admin.
function initializeAdminPage() {
    var refreshButton;
    var logoutButton;
    var pendingRefreshButton;

    if (!requireRole('admin')) {
        return;
    }

    updateAdminDate();
    initializeSessionForm();
    initializeCloseSessionButton();

    refreshButton = document.getElementById('refreshAttendanceButton');
    refreshButton.addEventListener('click', function () {
        if (currentSessionId) {
            loadAttendance(currentSessionId);
            setMessage(document.getElementById('activeSessionMessage'), 'Daftar absensi diperbarui.', 'success');
        } else {
            loadAdminSession();
        }
    });

    logoutButton = document.getElementById('logoutButton');
    logoutButton.addEventListener('click', logout);
    pendingRefreshButton = document.getElementById('refreshPendingUsersButton');
    pendingRefreshButton.addEventListener('click', function () {
        setMessage(document.getElementById('pendingUsersMessage'), '', '');
        loadPendingUsers();
    });
    loadAdminSession();
    loadPendingUsers();
}

// Mengatur tampilan dan kemampuan absen berdasarkan sesi dan lokasi yang tersedia.
function updateAttendanceButton() {
    var button = document.getElementById('attendanceButton');
    var canAttend = currentSessionId !== '' && currentSessionTimeStatus === 'BOLEH_ABSEN';
    var hasLocation = currentLatitude !== '' && currentLongitude !== '';

    button.disabled = !(canAttend && hasLocation);
}

// Memuat informasi sesi dan menentukan apakah waktu absen masih berlaku.
function loadUserSession() {
    var statusElement = document.getElementById('userSessionStatus');
    var infoElement = document.getElementById('userSessionInfo');

    statusElement.className = 'status-badge status-neutral';
    statusElement.textContent = 'Memeriksa';

    sendRequest('GET', 'cgi-bin/cek_sesi.sh', null, function (status, responseText) {
        var parts;
        var details;
        var statusText;

        if (status !== 200) {
            currentSessionId = '';
            currentSessionTimeStatus = '';
            clearElement(infoElement);
            infoElement.textContent = 'Gagal memeriksa sesi.';
            statusElement.textContent = 'Gagal memuat';
            updateAttendanceButton();
            setMessage(document.getElementById('attendanceMessage'), responseText, 'error');
            return;
        }

        parts = responseParts(responseText);
        if (parts[0] === 'AKTIF' && parts.length >= 7) {
            currentSessionId = parts[1];
            currentSessionTimeStatus = parts[6];
            clearElement(infoElement);
            details = document.createElement('div');
            details.className = 'session-detail-grid';
            appendSessionDetail(details, 'Nama sesi', parts[2]);
            appendSessionDetail(details, 'Tanggal', parts[3]);
            appendSessionDetail(details, 'Jam mulai', parts[4]);
            appendSessionDetail(details, 'Jam selesai', parts[5]);
            infoElement.appendChild(details);

            statusElement.className = 'status-badge status-active';
            if (currentSessionTimeStatus === 'BOLEH_ABSEN') {
                statusText = 'Waktu absen dibuka';
            } else if (currentSessionTimeStatus === 'BELUM_MULAI') {
                statusText = 'Belum mulai';
            } else {
                statusText = 'Waktu absen habis';
            }
            statusElement.textContent = statusText;
        } else {
            currentSessionId = '';
            currentSessionTimeStatus = '';
            clearElement(infoElement);
            if (parts[0] === 'TIDAK_AKTIF') {
                if (parts.length > 1) {
                    infoElement.textContent = parts[1];
                } else {
                    infoElement.textContent = 'Tidak ada sesi aktif hari ini.';
                }
                statusElement.textContent = 'Tidak ada sesi';
            } else {
                infoElement.textContent = responseText;
                statusElement.textContent = 'Terjadi kesalahan';
                setMessage(document.getElementById('attendanceMessage'), responseText, 'error');
            }
        }

        updateAttendanceButton();
    });
}

// Meminta lokasi terkini dari browser dan menampilkan koordinat yang diperoleh.
function getCurrentLocation() {
    var message = document.getElementById('locationMessage');

    if (!navigator.geolocation) {
        setMessage(message, 'Browser ini tidak mendukung fitur lokasi GPS.', 'error');
        return;
    }

    setMessage(message, 'Sedang mengambil lokasi GPS...', '');
    navigator.geolocation.getCurrentPosition(
        function (position) {
            currentLatitude = position.coords.latitude.toFixed(8);
            currentLongitude = position.coords.longitude.toFixed(8);
            document.getElementById('latitudeValue').textContent = currentLatitude;
            document.getElementById('longitudeValue').textContent = currentLongitude;
            setMessage(message, 'Lokasi berhasil diambil.', 'success');
            updateAttendanceButton();
        },
        function (error) {
            if (error.code === 1) {
                setMessage(message, 'Izin lokasi ditolak. Izinkan browser mengakses lokasi lalu coba lagi.', 'error');
            } else if (error.code === 2) {
                setMessage(message, 'Lokasi tidak tersedia. Periksa GPS atau jaringan perangkat.', 'error');
            } else if (error.code === 3) {
                setMessage(message, 'Pengambilan lokasi melewati batas waktu. Silakan coba lagi.', 'error');
            } else {
                setMessage(message, 'Lokasi gagal diambil.', 'error');
            }
        },
        {
            enableHighAccuracy: true,
            timeout: 15000,
            maximumAge: 0
        }
    );
}

// Mengirim username dan koordinat ke backend untuk divalidasi dan disimpan.
function submitAttendance() {
    var username = localStorage.getItem('absensi_username');
    var message = document.getElementById('attendanceMessage');
    var button = document.getElementById('attendanceButton');
    var data;

    if (!currentSessionId || currentSessionTimeStatus !== 'BOLEH_ABSEN') {
        setMessage(message, 'Belum ada sesi yang menerima absensi saat ini.', 'error');
        return;
    }
    if (currentLatitude === '' || currentLongitude === '') {
        setMessage(message, 'Ambil lokasi GPS sebelum mengirim absensi.', 'error');
        return;
    }

    data = encodeField('username', username) +
        '&' + encodeField('latitude', currentLatitude) +
        '&' + encodeField('longitude', currentLongitude);
    button.disabled = true;
    setMessage(message, 'Mengirim absensi dan koordinat...', '');

    sendRequest('POST', 'cgi-bin/absen.sh', data, function (status, responseText) {
        var parts;

        if (status !== 200) {
            setMessage(message, responseText || 'Tidak dapat menghubungi server absensi.', 'error');
            updateAttendanceButton();
            return;
        }

        parts = responseParts(responseText);
        if (parts[0] === 'OK') {
            if (parts.length >= 4) {
                setMessage(
                    message,
                    parts[1] + ' Koordinat terkirim: ' + parts[2] + ' | ' + parts[3],
                    'success'
                );
            } else {
                setMessage(message, parts.slice(1).join('|'), 'success');
            }
            currentSessionTimeStatus = '';
            updateAttendanceButton();
        } else {
            setMessage(message, parts.slice(1).join('|') || responseText, 'error');
            updateAttendanceButton();
        }
    });
}

// Menghubungkan tombol lokasi, absensi, pembaruan sesi, dan keluar.
function initializeUserPage() {
    var username;
    var refreshButton;
    var locationButton;
    var attendanceButton;
    var logoutButton;

    if (!requireRole('user')) {
        return;
    }

    username = localStorage.getItem('absensi_username');
    document.getElementById('greetingUsername').textContent = username;
    refreshButton = document.getElementById('refreshSessionButton');
    locationButton = document.getElementById('getLocationButton');
    attendanceButton = document.getElementById('attendanceButton');
    logoutButton = document.getElementById('logoutButton');

    refreshButton.addEventListener('click', loadUserSession);
    locationButton.addEventListener('click', getCurrentLocation);
    attendanceButton.addEventListener('click', submitAttendance);
    logoutButton.addEventListener('click', logout);
    loadUserSession();
}

// Memilih inisialisasi berdasarkan halaman yang sedang dibuka.
function initializeApp() {
    var pageName = document.body.getAttribute('data-page');

    if (pageName === 'login') {
        initializeLoginPage();
    } else if (pageName === 'register') {
        initializeRegistrationPage();
    } else if (pageName === 'admin') {
        initializeAdminPage();
    } else if (pageName === 'user') {
        initializeUserPage();
    }
}

initializeApp();

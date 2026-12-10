-- ==============================================================================
-- ЧАСТЬ 1. СОЗДАНИЕ СТРУКТУРЫ БД
-- ==============================================================================

-- Создаем базу данных, если ее еще нет. IF NOT EXISTS защищает от ошибки, если БД уже есть.
CREATE DATABASE IF NOT EXISTS car_rental_db;
-- Говорим СУБД, что дальше мы работаем именно в этой базе данных.
USE car_rental_db;

-- Удаляем старые таблицы (если они были), чтобы можно было перезапускать скрипт много раз без ошибок.
-- Порядок важен: сначала удаляем "дочерние" таблицы (где есть внешние ключи), потом "родительские".
DROP TABLE IF EXISTS analytics_data;
DROP TABLE IF EXISTS rentals_backup;
DROP TABLE IF EXISTS stats_log;
DROP TABLE IF EXISTS rentals;
DROP TABLE IF EXISTS cars;
DROP TABLE IF EXISTS clients;
DROP TABLE IF EXISTS managers;
DROP TABLE IF EXISTS categories;

-- 1. Таблица категорий автомобилей
CREATE TABLE categories (
    category_id VARCHAR(10) PRIMARY KEY, -- Уникальный ID категории (первичный ключ)
    category_name VARCHAR(50) NOT NULL,  -- Название категории (не может быть пустым)
    daily_rate DECIMAL(10, 2) CHECK (daily_rate > 0) -- Цена за день, обязательно больше нуля
);

-- 2. Таблица автомобилей
CREATE TABLE cars (
    car_id VARCHAR(10) PRIMARY KEY, -- Уникальный ID машины
    license_plate VARCHAR(15) UNIQUE NOT NULL, -- Номер авто (уникальный, не пустой)
    brand VARCHAR(50) NOT NULL, -- Марка машины
    category_id VARCHAR(10), -- ID категории (связь с таблицей categories)
    rent_count INT DEFAULT 0, -- Счетчик аренд (нужен для триггеров в 3 части)
    -- Создаем внешний ключ: category_id в этой таблице ссылается на category_id в categories
    CONSTRAINT fk_cars_categories FOREIGN KEY (category_id) REFERENCES categories(category_id) ON DELETE RESTRICT
);

-- 3. Таблица клиентов
CREATE TABLE clients (
    client_id VARCHAR(10) PRIMARY KEY, -- Уникальный ID клиента
    full_name VARCHAR(100) NOT NULL,   -- ФИО клиента
    phone VARCHAR(20) NOT NULL         -- Телефон
);

-- 4. Таблица менеджеров
CREATE TABLE managers (
    manager_id VARCHAR(10) PRIMARY KEY, -- Уникальный ID менеджера
    full_name VARCHAR(100) NOT NULL     -- ФИО менеджера
);

-- 5. Таблица аренды (связующая таблица)
CREATE TABLE rentals (
    car_id VARCHAR(10), -- ID машины
    client_id VARCHAR(10), -- ID клиента
    start_date DATE NOT NULL DEFAULT (CURRENT_DATE), -- Дата начала (по умолчанию сегодня)
    manager_id VARCHAR(10), -- ID менеджера
    end_date DATE CHECK (end_date > start_date), -- Дата конца должна быть больше даты начала
    total_amount DECIMAL(10, 2) CHECK (total_amount > 0), -- Сумма аренды > 0
    -- Первичный ключ составной: один и тот же клиент не может взять ту же машину в тот же день
    PRIMARY KEY (car_id, client_id, start_date),
    -- Внешние ключи для связи с другими таблицами
    CONSTRAINT fk_rentals_cars FOREIGN KEY (car_id) REFERENCES cars(car_id),
    CONSTRAINT fk_rentals_clients FOREIGN KEY (client_id) REFERENCES clients(client_id),
    CONSTRAINT fk_rentals_managers FOREIGN KEY (manager_id) REFERENCES managers(manager_id)
);

-- ТРИГГЕРЫ ДЛЯ ПРОВЕРКИ ДАТЫ
-- В MySQL нельзя использовать функцию CURRENT_DATE внутри ограничения CHECK. 
-- Поэтому делаем проверку "дата не в будущем" через триггеры.
DELIMITER // -- Меняем разделитель, чтобы MySQL воспринимал весь блок как одну команду
CREATE TRIGGER trg_rentals_check_start_date_insert
BEFORE INSERT ON rentals -- Срабатывает ПЕРЕД вставкой (INSERT)
FOR EACH ROW
BEGIN
    -- Если новая дата начала больше сегодняшней, выдаст ошибку
    IF NEW.start_date > CURRENT_DATE THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата начала аренды не может быть в будущем.';
    END IF;
END //

CREATE TRIGGER trg_rentals_check_start_date_update
BEFORE UPDATE ON rentals -- Срабатывает ПЕРЕД обновлением (UPDATE)
FOR EACH ROW
BEGIN
    -- Если обновленная дата больше сегодняшней, выдаст ошибку
    IF NEW.start_date > CURRENT_DATE THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата начала аренды не может быть в будущем.';
    END IF;
END //
DELIMITER ; -- Возвращаем стандартный разделитель (точку с запятой)

-- Изменение структуры таблицы (ALTER TABLE) по заданию
-- Добавляем временный столбец
ALTER TABLE cars ADD COLUMN temp_comment VARCHAR(50);
-- Сразу удаляем его (чтобы показать, что умеем пользоваться командой DROP COLUMN)
ALTER TABLE cars DROP COLUMN temp_comment;

-- Вставка тестовых данных (INSERT INTO)
INSERT INTO categories (category_id, category_name, daily_rate) VALUES
('C01', 'Эконом', 1500.00),
('C02', 'Комфорт', 2500.00),
('C03', 'Бизнес', 5000.00);

INSERT INTO cars (car_id, license_plate, brand, category_id) VALUES
('CAR001', 'А123ВС77', 'Toyota Camry', 'C02'),
('CAR002', 'В456ОР77', 'Kia Rio', 'C01'),
('CAR003', 'С789КН77', 'Mercedes E-class', 'C03');

INSERT INTO clients (client_id, full_name, phone) VALUES
('CL001', 'Иванов Иван Иванович', '+79001112233'),
('CL002', 'Петров Петр Петрович', '+79004445566'),
('CL003', 'Сидоров Сидор Сидорович', '+79007778899');

INSERT INTO managers (manager_id, full_name) VALUES
('M01', 'Смирнов А.В.'),
('M02', 'Кузнецова Е.М.');

-- Вставляем данные об аренде. (Даты ставим из прошлого 2023 года, чтобы триггер не выдал ошибку).
INSERT INTO rentals (car_id, client_id, start_date, manager_id, end_date, total_amount) VALUES
('CAR001', 'CL001', '2023-11-01', 'M01', '2023-11-05', 10000.00),
('CAR002', 'CL002', '2023-11-10', 'M02', '2023-11-12', 3000.00),
('CAR003', 'CL001', '2023-11-15', 'M01', '2023-11-18', 15000.00),
('CAR001', 'CL003', '2023-11-19', 'M02', '2023-11-22', 7500.00);

-- Обновление данных (UPDATE)
UPDATE categories SET daily_rate = 1600.00 WHERE category_id = 'C01';

-- Удаление данных (DELETE FROM)
DELETE FROM rentals WHERE car_id = 'CAR002' AND client_id = 'CL002' AND start_date = '2023-11-10';

-- Создание пользователей (CREATE USER) и выдача прав (GRANT)
-- Создаем менеджера (может только смотреть, добавлять и обновлять данные в некоторых таблицах)
CREATE USER IF NOT EXISTS 'manager_user'@'localhost' IDENTIFIED BY 'secure_password_123';
GRANT SELECT, INSERT, UPDATE ON car_rental_db.rentals TO 'manager_user'@'localhost';
GRANT SELECT, INSERT, UPDATE ON car_rental_db.cars TO 'manager_user'@'localhost';
GRANT SELECT, INSERT, UPDATE ON car_rental_db.clients TO 'manager_user'@'localhost';

-- Создаем админа (может делать всё)
CREATE USER IF NOT EXISTS 'admin_user'@'localhost' IDENTIFIED BY 'admin_password_456';
GRANT ALL PRIVILEGES ON car_rental_db.* TO 'admin_user'@'localhost';

-- Выгрузка метаданных (DESCRIBE) - показывает структуру таблицы
DESCRIBE rentals;


-- ==============================================================================
-- ЧАСТЬ 2. ЗАПРОСЫ
-- ==============================================================================

-- 1. Неявное соединение с фильтром (WHERE) и сортировкой (ORDER BY)
-- В FROM перечисляем таблицы через запятую, а связь делаем в WHERE
SELECT c.brand, cl.full_name, r.total_amount, r.start_date
FROM cars c, clients cl, rentals r
WHERE c.car_id = r.car_id AND cl.client_id = r.client_id AND r.total_amount > 5000
ORDER BY r.start_date DESC; -- Сортируем по дате (DESC = по убыванию)

-- 2. Явное соединение (JOIN). Заменяем ID на ИМЕНА.
-- Используем JOIN, чтобы подтянуть ФИО клиента (cl.full_name) и ФИО менеджера (m.full_name) вместо их ID.
SELECT 
    r.start_date, 
    cl.full_name AS client_name, -- Выводим имя клиента
    c.brand, 
    m.full_name AS manager_name, -- Выводим имя менеджера
    r.total_amount
FROM rentals r
JOIN clients cl ON r.client_id = cl.client_id -- Связь аренды и клиентов
JOIN cars c ON r.car_id = c.car_id            -- Связь аренды и машин
JOIN managers m ON r.manager_id = m.manager_id -- Связь аренды и менеджеров
ORDER BY r.start_date;

-- 3. Агрегация, группировка (GROUP BY) и фильтрация (HAVING)
-- Считаем статистику (количество, сумму, среднее, макс, мин) для каждой категории
SELECT cat.category_name, 
       COUNT(r.car_id) AS total_rentals, 
       SUM(r.total_amount) AS total_revenue, 
       AVG(r.total_amount) AS avg_check,
       MAX(r.total_amount) AS max_check,
       MIN(r.total_amount) AS min_check
FROM categories cat
JOIN cars c ON cat.category_id = c.category_id
JOIN rentals r ON c.car_id = r.car_id
GROUP BY cat.category_name -- Группируем по названию категории
HAVING SUM(r.total_amount) > 5000; -- Оставляем только те группы, где общая сумма больше 5000

-- 4. Вложенный запрос с оператором IN
-- Находим имена клиентов, которые брали машины категорий "Комфорт" или "Бизнес"
SELECT full_name FROM clients 
WHERE client_id IN ( -- IN проверяет, входит ли ID клиента в список, полученный из подзапроса
    SELECT r.client_id FROM rentals r
    JOIN cars c ON r.car_id = c.car_id
    JOIN categories cat ON c.category_id = cat.category_id
    WHERE cat.category_name IN ('Комфорт', 'Бизнес')
);

-- 5. Вложенный запрос с оператором ALL
-- Находим машины, у которых цена за день больше, чем у ВСЕХ машин категории "Эконом" (т.е. больше максимальной цены Эконома)
SELECT brand FROM cars c
JOIN categories cat ON c.category_id = cat.category_id
WHERE cat.daily_rate > ALL ( -- ALL означает "больше каждого значения в списке"
    SELECT daily_rate FROM categories WHERE category_name = 'Эконом'
);

-- 6. Функция управления потоком (IF) - простой аналог CASE
-- Если аренда длится 3 дня и меньше - пишем "Короткая", иначе "Длительная"
SELECT r.start_date, r.end_date, 
       DATEDIFF(r.end_date, r.start_date) AS days, -- DATEDIFF считает разницу в днях
       IF(DATEDIFF(r.end_date, r.start_date) <= 3, 'Короткая аренда', 'Длительная аренда') AS rental_type
FROM rentals r;

-- 7. Представление (VIEW)
-- Создаем виртуальную таблицу (view), которая хранит в себе результат этого запроса. Удобно, чтобы не писать запрос каждый раз.
CREATE OR REPLACE VIEW v_active_rentals AS
SELECT cl.full_name AS client, c.brand, r.start_date, r.end_date
FROM rentals r
JOIN cars c ON r.car_id = c.car_id
JOIN clients cl ON r.client_id = cl.client_id;

-- 8. Временное представление (оператор WITH)
-- Работает как VIEW, но существует только на время выполнения этого конкретного запроса.
WITH manager_stats AS (
    SELECT m.full_name AS manager, SUM(r.total_amount) AS revenue
    FROM managers m
    JOIN rentals r ON m.manager_id = r.manager_id
    GROUP BY m.full_name
)
SELECT * FROM manager_stats WHERE revenue > 5000;

-- 9. Анализ и оптимизация
-- Создаем индекс по столбцу start_date. Это ускорит поиск по дате (как оглавление в книге).
CREATE INDEX idx_rentals_start_date ON rentals(start_date);
-- EXPLAIN показывает, как база данных будет выполнять запрос (использует ли она индексы или нет).
EXPLAIN SELECT * FROM rentals WHERE start_date = '2023-11-19';

-- 10. Механизм транзакций
-- START TRANSACTION начинает транзакцию. Если что-то пойдет не так, можно сделать ROLLBACK (откат).
START TRANSACTION;
    INSERT INTO rentals (car_id, client_id, start_date, manager_id, end_date, total_amount)
    VALUES ('CAR002', 'CL003', '2023-11-25', 'M01', '2023-11-28', 4500.00);
COMMIT; -- COMMIT сохраняет изменения навсегда.

-- 11. Динамический запрос (PREPARE, EXECUTE)
-- Позволяет подготовить запрос с "дырками" (знаками ?), а потом подставить в них значения.
PREPARE stmt FROM 'SELECT * FROM rentals WHERE start_date BETWEEN ? AND ?';
SET @date1 = '2023-11-01'; -- Пользовательская переменная (начинается с @)
SET @date2 = '2023-11-30';
EXECUTE stmt USING @date1, @date2; -- Выполняем, подставляя даты
DEALLOCATE PREPARE stmt; -- Удаляем подготовленный запрос из памяти


-- ==============================================================================
-- ЧАСТЬ 3. ПРОЦЕДУРНЫЕ РАСШИРЕНИЯ SQL
-- ==============================================================================

-- Создаем таблицу для логов, куда процедура будет записывать статистику
CREATE TABLE IF NOT EXISTS stats_log (
    log_id INT AUTO_INCREMENT PRIMARY KEY,
    log_date DATE NOT NULL,
    avg_amount DECIMAL(10,2),
    sum_amount DECIMAL(10,2)
);

-- 1. ХРАНИМАЯ ПРОЦЕДУРА (PROCEDURE)
-- Считает статистику по арендам и записывает её в таблицу stats_log.
DELIMITER //
CREATE PROCEDURE calculate_and_log_stats()
BEGIN
    -- ЭТО ЛОКАЛЬНЫЕ ПЕРЕМЕННЫЕ. Они существуют только внутри BEGIN...END.
    DECLARE v_avg DECIMAL(10,2);
    DECLARE v_sum DECIMAL(10,2);
    
    -- Записываем среднее и общую сумму в наши локальные переменные
    SELECT AVG(total_amount), SUM(total_amount) INTO v_avg, v_sum FROM rentals;
    
    -- Вставляем новую строку в лог с текущей датой и нашими переменными
    INSERT INTO stats_log (log_date, avg_amount, sum_amount)
    VALUES (CURRENT_DATE, v_avg, v_sum);
END //
DELIMITER ;

-- Вызываем процедуру
CALL calculate_and_log_stats();

-- 2. ХРАНИМАЯ ФУНКЦИЯ (FUNCTION)
-- Считает количество аренд для конкретной категории (например, 'Комфорт') и возвращает это число.
DELIMITER //
CREATE FUNCTION get_rental_count_by_category(p_cat_name VARCHAR(50))
RETURNS INT -- Функция возвращает целое число
DETERMINISTIC -- Говорит MySQL, что при одинаковых входных данных результат всегда будет одинаковым
BEGIN
    -- ЛОКАЛЬНАЯ ПЕРЕМЕННАЯ
    DECLARE v_count INT;
    
    -- Считаем количество и записываем результат в переменную v_count
    SELECT COUNT(r.car_id) INTO v_count
    FROM rentals r
    JOIN cars c ON r.car_id = c.car_id
    JOIN categories cat ON c.category_id = cat.category_id
    WHERE cat.category_name = p_cat_name;
    
    RETURN v_count; -- Возвращаем результат
END //
DELIMITER ;

-- Вызываем функцию в SELECT
SELECT get_rental_count_by_category('Комфорт') AS comfort_rentals;

-- 3. ТРИГГЕРЫ (автоматический подсчет)
-- При добавлении новой аренды (INSERT) счетчик rent_count у машины увеличивается на 1.
DELIMITER //
CREATE TRIGGER trg_increment_rent_count
AFTER INSERT ON rentals
FOR EACH ROW
BEGIN
    UPDATE cars SET rent_count = rent_count + 1 WHERE car_id = NEW.car_id; -- NEW.car_id - это ID только что добавленной записи
END //

-- При удалении аренды (DELETE) счетчик уменьшается на 1.
CREATE TRIGGER trg_decrement_rent_count
AFTER DELETE ON rentals
FOR EACH ROW
BEGIN
    UPDATE cars SET rent_count = rent_count - 1 WHERE car_id = OLD.car_id; -- OLD.car_id - это ID удаляемой записи
END //
DELIMITER ;

-- 4. КУРСОР (CURSOR)
-- Курсор - это инструмент, который позволяет перебирать строки по одной (как цикл for).
-- Здесь копируем все данные из rentals в rentals_backup.
CREATE TABLE IF NOT EXISTS rentals_backup LIKE rentals; -- Создаем пустую копию таблицы

DELIMITER //
CREATE PROCEDURE backup_rentals_cursor()
BEGIN
    -- Объявляем переменные, в которые будем временно складывать данные из строк
    DECLARE done INT DEFAULT FALSE;
    DECLARE v_car, v_client, v_manager VARCHAR(10);
    DECLARE v_start, v_end DATE;
    DECLARE v_total DECIMAL(10,2);
    
    -- Объявляем сам курсор (какие данные он будет перебирать)
    DECLARE cur CURSOR FOR SELECT car_id, client_id, start_date, manager_id, end_date, total_amount FROM rentals;
    
    -- Обработчик: если строки закончились, ставим флаг done = TRUE (чтобы выйти из цикла)
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = TRUE;
    
    TRUNCATE TABLE rentals_backup; -- Очищаем бэкап перед копированием
    
    OPEN cur; -- Открываем курсор
    read_loop: LOOP -- Запускаем бесконечный цикл
        -- Берем одну строку из курсора и кладем в переменные
        FETCH cur INTO v_car, v_client, v_start, v_manager, v_end, v_total;
        
        IF done THEN -- Если строки закончились
            LEAVE read_loop; -- Выходим из цикла
        END IF;
        
        -- Вставляем данные в таблицу бэкапа
        INSERT INTO rentals_backup VALUES (v_car, v_client, v_start, v_manager, v_end, v_total);
    END LOOP;
    CLOSE cur; -- Закрываем курсор
END //
DELIMITER ;

CALL backup_rentals_cursor();
SELECT COUNT(*) AS backup_rows FROM rentals_backup;


-- ==============================================================================
-- ЧАСТЬ 4. АНАЛИТИКА ДАННЫХ
-- ==============================================================================

-- Создаем таблицу для аналитики
DROP TABLE IF EXISTS analytics_data;
CREATE TABLE analytics_data (
    id INT AUTO_INCREMENT PRIMARY KEY,
    raw_date VARCHAR(20),     -- Дата в виде текста (чтобы потом потренироваться её преобразовывать)
    raw_amount VARCHAR(20),   -- Сумма в виде текста (иногда там запятая вместо точки)
    category VARCHAR(50)
);

-- Вставляем 20 строк данных (имитируем загрузку из файла).
-- Специально добавили: NULL (пропуски), дубликаты, запятые вместо точек и один "выброс" (1000.00).
INSERT INTO analytics_data (raw_date, raw_amount, category) VALUES
('2023-01-01', '100.50', 'Эконом'), ('2023-01-02', '200,00', 'Комфорт'),
('2023-01-03', NULL, 'Эконом'), ('2023-01-04', '150.00', 'Бизнес'),
('2023-01-01', '100.50', 'Эконом'), -- Дубликат
('2023-01-06', '1000.00', 'Бизнес'), -- Выброс (слишком большая сумма)
('2023-01-07', '120.00', 'Эконом'), ('2023-01-08', '210,50', 'Комфорт'),
('2023-01-09', '130.00', 'Эконом'), ('2023-01-10', NULL, 'Комфорт'),
('2023-01-11', '140.00', 'Бизнес'), ('2023-01-12', '150.00', 'Эконом'),
('2023-01-13', '160.00', 'Эконом'), ('2023-01-14', '170.00', 'Комфорт'),
('2023-01-15', '180.00', 'Бизнес'), ('2023-01-16', '190.00', 'Эконом'),
('2023-01-17', '200.00', 'Комфорт'), ('2023-01-18', '210.00', 'Бизнес'),
('2023-01-19', '220.00', 'Эконом'), ('2023-01-20', '230.00', 'Комфорт');

-- 1. Проверка на пропуски (IS NULL)
SELECT * FROM analytics_data WHERE raw_amount IS NULL OR raw_date IS NULL;

-- 2. Обнаружение дубликатов (ищем записи, которые встречаются больше 1 раза)
SELECT raw_date, raw_amount, category, COUNT(*) AS dup_count
FROM analytics_data
GROUP BY raw_date, raw_amount, category
HAVING COUNT(*) > 1;

-- 3. Преобразование типов данных (CONVERT, REPLACE, STR_TO_DATE)
-- REPLACE заменяет запятую на точку. CONVERT переводит текст в число (DECIMAL). 
-- STR_TO_DATE переводит текст в дату.
SELECT 
    id, 
    STR_TO_DATE(raw_date, '%Y-%m-%d') AS parsed_date,
    CONVERT(REPLACE(raw_amount, ',', '.'), DECIMAL(10,2)) AS parsed_amount,
    category
FROM analytics_data
WHERE raw_amount IS NOT NULL;

-- 4. Вычисление описательных статистик (среднее, стандартное отклонение и т.д.)
SELECT 
    AVG(CONVERT(REPLACE(raw_amount, ',', '.'), DECIMAL(10,2))) AS avg_amount, -- Среднее
    STDDEV(CONVERT(REPLACE(raw_amount, ',', '.'), DECIMAL(10,2))) AS std_dev, -- Стандартное отклонение
    MAX(CONVERT(REPLACE(raw_amount, ',', '.'), DECIMAL(10,2))) AS max_amount, -- Максимум
    MIN(CONVERT(REPLACE(raw_amount, ',', '.'), DECIMAL(10,2))) AS min_amount  -- Минимум
FROM analytics_data WHERE raw_amount IS NOT NULL;

-- 5. Оконные функции (Ранжирование, Разбивка на группы, Смещение)
SELECT 
    id,
    raw_amount,
    -- DENSE_RANK присваивает ранг (1, 2, 3...). Если значения одинаковые, ранг тоже одинаковый (без пропусков).
    DENSE_RANK() OVER (ORDER BY raw_amount DESC) AS amount_rank,
    -- NTILE(4) разбивает все строки на 4 равные группы (квартили) и пишет номер группы.
    NTILE(4) OVER (ORDER BY raw_amount DESC) AS quartile,
    -- LAG смотрит на предыдущую строку и показывает её значение. Удобно для сравнения "сейчас" и "было".
    LAG(raw_amount, 1) OVER (ORDER BY id) AS prev_amount
FROM analytics_data
WHERE raw_amount IS NOT NULL;

-- 6. Скользящее среднее (Фреймы ROWS)
-- Считаем среднее не по всей таблице, а по "окну" (текущая строка + 2 предыдущие).
SELECT 
    id,
    raw_amount,
    -- ROWS BETWEEN 2 PRECEDING AND CURRENT ROW означает: взять 2 строки до текущей и саму текущую.
    AVG(CONVERT(REPLACE(raw_amount, ',', '.'), DECIMAL(10,2))) 
        OVER (ORDER BY id ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS moving_avg_3_rows
FROM analytics_data
WHERE raw_amount IS NOT NULL;

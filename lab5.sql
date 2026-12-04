-- ==============================================================================
-- ЧАСТЬ 1. СОЗДАНИЕ СТРУКТУРЫ БД
-- ==============================================================================
CREATE DATABASE IF NOT EXISTS car_rental_db;
USE car_rental_db;

-- Удаляем старые таблицы, если они есть (чтобы скрипт можно было перезапускать)
DROP TABLE IF EXISTS rentals_backup;
DROP TABLE IF EXISTS stats_log;
DROP TABLE IF EXISTS rentals;
DROP TABLE IF EXISTS cars;
DROP TABLE IF EXISTS clients;
DROP TABLE IF EXISTS managers;
DROP TABLE IF EXISTS categories;

CREATE TABLE categories (
    category_id VARCHAR(10) PRIMARY KEY,
    category_name VARCHAR(50) NOT NULL,
    daily_rate DECIMAL(10, 2) CHECK (daily_rate > 0)
);

CREATE TABLE cars (
    car_id VARCHAR(10) PRIMARY KEY,
    license_plate VARCHAR(15) UNIQUE NOT NULL,
    brand VARCHAR(50) NOT NULL,
    category_id VARCHAR(10),
    rent_count INT DEFAULT 0, -- Понадобится для триггеров в Части 3
    CONSTRAINT fk_cars_categories FOREIGN KEY (category_id) REFERENCES categories(category_id) ON DELETE RESTRICT
);

CREATE TABLE clients (
    client_id VARCHAR(10) PRIMARY KEY,
    full_name VARCHAR(100) NOT NULL,
    phone VARCHAR(20) NOT NULL
);

CREATE TABLE managers (
    manager_id VARCHAR(10) PRIMARY KEY,
    full_name VARCHAR(100) NOT NULL
);

-- Таблица rentals
CREATE TABLE rentals (
    car_id VARCHAR(10),
    client_id VARCHAR(10),
    start_date DATE NOT NULL DEFAULT (CURRENT_DATE),
    manager_id VARCHAR(10),
    end_date DATE CHECK (end_date > start_date),
    total_amount DECIMAL(10, 2) CHECK (total_amount > 0),
    PRIMARY KEY (car_id, client_id, start_date),
    CONSTRAINT fk_rentals_cars FOREIGN KEY (car_id) REFERENCES cars(car_id),
    CONSTRAINT fk_rentals_clients FOREIGN KEY (client_id) REFERENCES clients(client_id),
    CONSTRAINT fk_rentals_managers FOREIGN KEY (manager_id) REFERENCES managers(manager_id)
);

-- Триггеры для проверки даты (вместо CHECK с CURRENT_DATE, чтобы не было ошибки 1901)
DELIMITER //
CREATE TRIGGER trg_rentals_check_start_date_insert
BEFORE INSERT ON rentals
FOR EACH ROW
BEGIN
    IF NEW.start_date > CURRENT_DATE THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата начала аренды не может быть в будущем.';
    END IF;
END //

CREATE TRIGGER trg_rentals_check_start_date_update
BEFORE UPDATE ON rentals
FOR EACH ROW
BEGIN
    IF NEW.start_date > CURRENT_DATE THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата начала аренды не может быть в будущем.';
    END IF;
END //
DELIMITER ;

-- ALTER TABLE
ALTER TABLE cars ADD COLUMN temp_comment VARCHAR(50);
ALTER TABLE cars DROP COLUMN temp_comment;

-- Вставка данных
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

INSERT INTO rentals (car_id, client_id, start_date, manager_id, end_date, total_amount) VALUES
('CAR001', 'CL001', '2023-11-01', 'M01', '2023-11-05', 10000.00),
('CAR002', 'CL002', '2023-11-10', 'M02', '2023-11-12', 3000.00),
('CAR003', 'CL001', '2023-11-15', 'M01', '2023-11-18', 15000.00),
('CAR001', 'CL003', '2023-11-19', 'M02', '2023-11-22', 7500.00);

UPDATE categories SET daily_rate = 1600.00 WHERE category_id = 'C01';
DELETE FROM rentals WHERE car_id = 'CAR002' AND client_id = 'CL002' AND start_date = '2023-11-10';

-- Пользователи и права
CREATE USER IF NOT EXISTS 'manager_user'@'localhost' IDENTIFIED BY 'secure_password_123';
GRANT SELECT, INSERT, UPDATE ON car_rental_db.rentals TO 'manager_user'@'localhost';
GRANT ALL PRIVILEGES ON car_rental_db.* TO 'admin_user'@'localhost';

DESCRIBE rentals;


-- ==============================================================================
-- ЧАСТЬ 2. ЗАПРОСЫ
-- ==============================================================================

-- 1. Неявное соединение с WHERE и ORDER BY
SELECT c.brand, cl.full_name, r.total_amount, r.start_date
FROM cars c, clients cl, rentals r
WHERE c.car_id = r.car_id AND cl.client_id = r.client_id AND r.total_amount > 5000
ORDER BY r.start_date DESC;

-- 2. Явное соединение (JOIN) с заменой ID на full_name (как просил препод)
SELECT r.start_date, cl.full_name AS client_name, c.brand, m.full_name AS manager_name, r.total_amount
FROM rentals r
JOIN clients cl ON r.client_id = cl.client_id
JOIN cars c ON r.car_id = c.car_id
JOIN managers m ON r.manager_id = m.manager_id
ORDER BY r.start_date;

-- 3. Агрегация, GROUP BY, HAVING
SELECT cat.category_name, 
       COUNT(r.car_id) AS total_rentals, 
       SUM(r.total_amount) AS total_revenue, 
       AVG(r.total_amount) AS avg_check,
       MAX(r.total_amount) AS max_check,
       MIN(r.total_amount) AS min_check
FROM categories cat
JOIN cars c ON cat.category_id = c.category_id
JOIN rentals r ON c.car_id = r.car_id
GROUP BY cat.category_name
HAVING SUM(r.total_amount) > 5000;

-- 4. Вложенный запрос с IN
SELECT full_name FROM clients 
WHERE client_id IN (
    SELECT r.client_id FROM rentals r
    JOIN cars c ON r.car_id = c.car_id
    JOIN categories cat ON c.category_id = cat.category_id
    WHERE cat.category_name IN ('Комфорт', 'Бизнес')
);

-- 5. Вложенный запрос с ALL
SELECT brand FROM cars c
JOIN categories cat ON c.category_id = cat.category_id
WHERE cat.daily_rate > ALL (
    SELECT daily_rate FROM categories WHERE category_name = 'Эконом'
);

-- 6. Функции управления потоком (IF)
SELECT r.start_date, r.end_date, 
       DATEDIFF(r.end_date, r.start_date) AS days,
       IF(DATEDIFF(r.end_date, r.start_date) <= 3, 'Короткая аренда', 'Длительная аренда') AS rental_type
FROM rentals r;

-- 7. Представление (VIEW)
CREATE OR REPLACE VIEW v_active_rentals AS
SELECT cl.full_name AS client, c.brand, r.start_date, r.end_date
FROM rentals r
JOIN cars c ON r.car_id = c.car_id
JOIN clients cl ON r.client_id = cl.client_id;

-- 8. Временное представление (WITH)
WITH manager_stats AS (
    SELECT m.full_name AS manager, SUM(r.total_amount) AS revenue
    FROM managers m
    JOIN rentals r ON m.manager_id = r.manager_id
    GROUP BY m.full_name
)
SELECT * FROM manager_stats WHERE revenue > 5000;

-- 9. Анализ и оптимизация
CREATE INDEX idx_rentals_start_date ON rentals(start_date);
EXPLAIN SELECT * FROM rentals WHERE start_date = '2023-11-19';

-- 10. Транзакция
START TRANSACTION;
    INSERT INTO rentals (car_id, client_id, start_date, manager_id, end_date, total_amount)
    VALUES ('CAR002', 'CL003', '2023-11-25', 'M01', '2023-11-28', 4500.00);
COMMIT;

-- 11. Динамический запрос (Выполнять по одной строке, если phpMyAdmin ругается!)
PREPARE stmt FROM 'SELECT * FROM rentals WHERE start_date BETWEEN ? AND ?';
SET @date1 = '2023-11-01';
SET @date2 = '2023-11-30';
EXECUTE stmt USING @date1, @date2;
DEALLOCATE PREPARE stmt;


-- ==============================================================================
-- ЧАСТЬ 3. ПРОЦЕДУРНЫЕ РАСШИРЕНИЯ
-- ==============================================================================

-- 1. Хранимая процедура с ЛОКАЛЬНЫМИ ПЕРЕМЕННЫМИ (расчет статистики)
CREATE TABLE IF NOT EXISTS stats_log (
    log_id INT AUTO_INCREMENT PRIMARY KEY,
    log_date DATE NOT NULL,
    avg_amount DECIMAL(10,2),
    sum_amount DECIMAL(10,2)
);

DELIMITER //
CREATE PROCEDURE calculate_and_log_stats()
BEGIN
    -- ЛОКАЛЬНЫЕ ПЕРЕМЕННЫЕ (доступны только внутри процедуры)
    DECLARE v_avg DECIMAL(10,2);
    DECLARE v_sum DECIMAL(10,2);
    
    SELECT AVG(total_amount), SUM(total_amount) INTO v_avg, v_sum FROM rentals;
    
    INSERT INTO stats_log (log_date, avg_amount, sum_amount)
    VALUES (CURRENT_DATE, v_avg, v_sum);
END //
DELIMITER ;

CALL calculate_and_log_stats();

-- 2. Хранимая функция с ЛОКАЛЬНОЙ ПЕРЕМЕННОЙ
DELIMITER //
CREATE FUNCTION get_rental_count_by_category(p_cat_name VARCHAR(50))
RETURNS INT
DETERMINISTIC
BEGIN
    DECLARE v_count INT;
    
    SELECT COUNT(r.car_id) INTO v_count
    FROM rentals r
    JOIN cars c ON r.car_id = c.car_id
    JOIN categories cat ON c.category_id = cat.category_id
    WHERE cat.category_name = p_cat_name;
    
    RETURN v_count;
END //
DELIMITER ;

SELECT get_rental_count_by_category('Комфорт') AS comfort_rentals;

-- 3. ТРИГГЕРЫ (автоматический подсчет при добавлении/удалении аренды)
DELIMITER //
CREATE TRIGGER trg_increment_rent_count
AFTER INSERT ON rentals
FOR EACH ROW
BEGIN
    UPDATE cars SET rent_count = rent_count + 1 WHERE car_id = NEW.car_id;
END //

CREATE TRIGGER trg_decrement_rent_count
AFTER DELETE ON rentals
FOR EACH ROW
BEGIN
    UPDATE cars SET rent_count = rent_count - 1 WHERE car_id = OLD.car_id;
END //
DELIMITER ;

-- Проверка работы триггера (добавим и удалим запись)
INSERT INTO rentals VALUES ('CAR003', 'CL002', '2023-11-28', 'M01', '2023-11-30', 5000.00);
SELECT car_id, rent_count FROM cars WHERE car_id = 'CAR003';
DELETE FROM rentals WHERE car_id = 'CAR003' AND client_id = 'CL002' AND start_date = '2023-11-28';

-- 4. КУРСОР (Резервное копирование таблицы rentals)
CREATE TABLE IF NOT EXISTS rentals_backup LIKE rentals;

DELIMITER //
CREATE PROCEDURE backup_rentals_cursor()
BEGIN
    DECLARE done INT DEFAULT FALSE;
    DECLARE v_car, v_client, v_manager VARCHAR(10);
    DECLARE v_start, v_end DATE;
    DECLARE v_total DECIMAL(10,2);
    
    -- Объявление курсора
    DECLARE cur CURSOR FOR SELECT car_id, client_id, start_date, manager_id, end_date, total_amount FROM rentals;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = TRUE;
    
    -- Очищаем бэкап перед копированием
    TRUNCATE TABLE rentals_backup;
    
    OPEN cur;
    read_loop: LOOP
        FETCH cur INTO v_car, v_client, v_start, v_manager, v_end, v_total;
        IF done THEN
            LEAVE read_loop;
        END IF;
        INSERT INTO rentals_backup VALUES (v_car, v_client, v_start, v_manager, v_end, v_total);
    END LOOP;
    CLOSE cur;
END //
DELIMITER ;

CALL backup_rentals_cursor();
SELECT COUNT(*) AS backup_rows FROM rentals_backup;


-- ==============================================================================
-- ЧАСТЬ 4. АНАЛИТИКА ДАННЫХ
-- ==============================================================================

DROP TABLE IF EXISTS analytics_data;
CREATE TABLE analytics_data (
    id INT AUTO_INCREMENT PRIMARY KEY,
    raw_date VARCHAR(20),     -- Строковая дата для демонстрации STR_TO_DATE
    raw_amount VARCHAR(20),   -- Строковая сумма для CONVERT и REPLACE
    category VARCHAR(50)
);

-- Имитация загрузки датасета (20 строк, содержащих NULL, дубликаты и выбросы)
INSERT INTO analytics_data (raw_date, raw_amount, category) VALUES
('2023-01-01', '100.50', 'Эконом'), ('2023-01-02', '200,00', 'Комфорт'),
('2023-01-03', NULL, 'Эконом'), ('2023-01-04', '150.00', 'Бизнес'),
('2023-01-01', '100.50', 'Эконом'), -- Дубликат
('2023-01-06', '1000.00', 'Бизнес'), -- Выброс
('2023-01-07', '120.00', 'Эконом'), ('2023-01-08', '210,50', 'Комфорт'),
('2023-01-09', '130.00', 'Эконом'), ('2023-01-10', NULL, 'Комфорт'),
('2023-01-11', '140.00', 'Бизнес'), ('2023-01-12', '150.00', 'Эконом'),
('2023-01-13', '160.00', 'Эконом'), ('2023-01-14', '170.00', 'Комфорт'),
('2023-01-15', '180.00', 'Бизнес'), ('2023-01-16', '190.00', 'Эконом'),
('2023-01-17', '200.00', 'Комфорт'), ('2023-01-18', '210.00', 'Бизнес'),
('2023-01-19', '220.00', 'Эконом'), ('2023-01-20', '230.00', 'Комфорт');

-- (Пример команды LOAD DATA, если бы у нас был файл)
-- LOAD DATA INFILE '/path/to/dataset.csv' INTO TABLE analytics_data FIELDS TERMINATED BY ',' LINES TERMINATED BY '\n' IGNORE 1 ROWS;

-- 1. Поиск пропусков (NULL)
SELECT * FROM analytics_data WHERE raw_amount IS NULL OR raw_date IS NULL;

-- 2. Поиск дубликатов
SELECT raw_date, raw_amount, category, COUNT(*) AS dup_count
FROM analytics_data
GROUP BY raw_date, raw_amount, category
HAVING COUNT(*) > 1;

-- 3. Унификация и преобразование типов (CONVERT, REPLACE, STR_TO_DATE)
-- Меняем запятую на точку и конвертируем в число, дату переводим в формат DATE
SELECT 
    id, 
    STR_TO_DATE(raw_date, '%Y-%m-%d') AS parsed_date,
    CONVERT(REPLACE(raw_amount, ',', '.'), DECIMAL(10,2)) AS parsed_amount,
    category
FROM analytics_data
WHERE raw_amount IS NOT NULL;

-- 4. Вычисление описательных статистик (среднее, стандартное отклонение и т.д.)
SELECT 
    AVG(CONVERT(REPLACE(raw_amount, ',', '.'), DECIMAL(10,2))) AS avg_amount,
    STDDEV(CONVERT(REPLACE(raw_amount, ',', '.'), DECIMAL(10,2))) AS std_dev,
    MAX(CONVERT(REPLACE(raw_amount, ',', '.'), DECIMAL(10,2))) AS max_amount,
    MIN(CONVERT(REPLACE(raw_amount, ',', '.'), DECIMAL(10,2))) AS min_amount
FROM analytics_data WHERE raw_amount IS NOT NULL;

-- 5. Ранжирование (DENSE_RANK), Разбивка на группы (NTILE) и Смещение (LAG)
SELECT 
    id,
    raw_amount,
    DENSE_RANK() OVER (ORDER BY raw_amount DESC) AS amount_rank,
    NTILE(4) OVER (ORDER BY raw_amount DESC) AS quartile,
    LAG(raw_amount, 1) OVER (ORDER BY id) AS prev_amount
FROM analytics_data
WHERE raw_amount IS NOT NULL;

-- 6. Скользящее среднее (Фреймы ROWS)
SELECT 
    id,
    raw_amount,
    AVG(CONVERT(REPLACE(raw_amount, ',', '.'), DECIMAL(10,2))) 
        OVER (ORDER BY id ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS moving_avg_3_rows
FROM analytics_data
WHERE raw_amount IS NOT NULL;

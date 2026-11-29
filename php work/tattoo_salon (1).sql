-- phpMyAdmin SQL Dump
-- База данных CRM тату-салона: `tattoo_salon`
-- Совместимость: MySQL 8.0+ / MariaDB 10.4+

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";

/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

-- --------------------------------------------------------
-- Структура таблицы `appointments`
-- --------------------------------------------------------

CREATE TABLE `appointments` (
  `id` int NOT NULL,
  `client_id` int NOT NULL,
  `master_id` int NOT NULL,
  `service_id` int NOT NULL,
  `appointment_date` date NOT NULL,
  `appointment_time` time NOT NULL,
  `status` enum('запланировано','выполнено','отменено') DEFAULT 'запланировано'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO `appointments` (`id`, `client_id`, `master_id`, `service_id`, `appointment_date`, `appointment_time`, `status`) VALUES
(1, 1, 1, 1, '2026-11-10', '14:00:00', 'запланировано'),
(2, 2, 2, 3, '2026-11-12', '11:00:00', 'запланировано');

-- --------------------------------------------------------
-- Структура таблицы `clients`
-- --------------------------------------------------------

CREATE TABLE `clients` (
  `id` int NOT NULL,
  `full_name` varchar(100) NOT NULL,
  `phone` varchar(20) DEFAULT NULL,
  `email` varchar(100) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO `clients` (`id`, `full_name`, `phone`, `email`) VALUES
(1, 'Анна Петрова', '+7-999-123-45-67', 'anna@example.com'),
(2, 'Иван Сидоров', '+7-999-765-43-21', 'ivan@example.com'),
(3, 'Ярослав Соколов', '+7-999-555-12-34', 'yaroslav@example.com');

-- --------------------------------------------------------
-- Структура таблицы `masters`
-- --------------------------------------------------------

CREATE TABLE `masters` (
  `id` int NOT NULL,
  `full_name` varchar(100) NOT NULL,
  `specialization` varchar(100) DEFAULT NULL,
  `phone` varchar(20) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO `masters` (`id`, `full_name`, `specialization`, `phone`) VALUES
(1, 'Алексей Морозов', 'Реализм', '+7-999-111-22-33'),
(2, 'Мария Волкова', 'Олдскул', '+7-999-444-55-66');

-- --------------------------------------------------------
-- Структура таблицы `services`
-- --------------------------------------------------------

CREATE TABLE `services` (
  `id` int NOT NULL,
  `name` varchar(150) NOT NULL,
  `price` decimal(10,2) NOT NULL,
  `duration_minutes` int DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO `services` (`id`, `name`, `price`, `duration_minutes`) VALUES
(1, 'Татуировка (сеанс 3 часа)', '15000.00', 180),
(2, 'Коррекция татуировки', '5000.00', 60),
(3, 'Перекрытие (cover-up)', '20000.00', 240);

-- --------------------------------------------------------
-- Структура таблицы `users`
-- --------------------------------------------------------

CREATE TABLE `users` (
  `id` int NOT NULL,
  `username` varchar(50) NOT NULL,
  `password` varchar(255) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Учётная запись администратора по умолчанию: admin / admin123
-- Пароль хранится в виде bcrypt-хэша. Сгенерировать новый хэш:
-- php -r "echo password_hash('новый_пароль', PASSWORD_BCRYPT);"
INSERT INTO `users` (`id`, `username`, `password`) VALUES
(1, 'admin', '$2y$10$oHu6uFibIusvNG11Zn.AteMaxkRo9wjbZrGLNh0Sv9oNGHuWD58oq');

-- --------------------------------------------------------
-- Индексы и ограничения
-- --------------------------------------------------------

ALTER TABLE `appointments`
  ADD PRIMARY KEY (`id`),
  ADD KEY `client_id` (`client_id`),
  ADD KEY `master_id` (`master_id`),
  ADD KEY `service_id` (`service_id`);

ALTER TABLE `clients`
  ADD PRIMARY KEY (`id`);

ALTER TABLE `masters`
  ADD PRIMARY KEY (`id`);

ALTER TABLE `services`
  ADD PRIMARY KEY (`id`);

ALTER TABLE `users`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `uq_users_username` (`username`);

-- --------------------------------------------------------
-- AUTO_INCREMENT
-- --------------------------------------------------------

ALTER TABLE `appointments`
  MODIFY `id` int NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=3;

ALTER TABLE `clients`
  MODIFY `id` int NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

ALTER TABLE `masters`
  MODIFY `id` int NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=3;

ALTER TABLE `services`
  MODIFY `id` int NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

ALTER TABLE `users`
  MODIFY `id` int NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=2;

-- --------------------------------------------------------
-- Внешние ключи
-- --------------------------------------------------------

ALTER TABLE `appointments`
  ADD CONSTRAINT `appointments_ibfk_1` FOREIGN KEY (`client_id`) REFERENCES `clients` (`id`) ON DELETE CASCADE,
  ADD CONSTRAINT `appointments_ibfk_2` FOREIGN KEY (`master_id`) REFERENCES `masters` (`id`) ON DELETE CASCADE,
  ADD CONSTRAINT `appointments_ibfk_3` FOREIGN KEY (`service_id`) REFERENCES `services` (`id`) ON DELETE CASCADE;

COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;

CREATE DATABASE Ss12;
USE Ss12;

CREATE TABLE Users (
    user_id INT PRIMARY KEY AUTO_INCREMENT,
    username VARCHAR(50) UNIQUE NOT NULL,
    password VARCHAR(255) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE Posts (
    post_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT NOT NULL,
    content TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES Users(user_id)
);

CREATE TABLE Comments (
    comment_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT NOT NULL,
    user_id INT NOT NULL,
    content TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (post_id) REFERENCES Posts(post_id),
    FOREIGN KEY (user_id) REFERENCES Users(user_id)
);

CREATE TABLE Friends (
    user_id INT NOT NULL,
    friend_id INT NOT NULL,
    status VARCHAR(20) CHECK (status IN ('pending', 'accepted')),
    PRIMARY KEY (user_id, friend_id),
    FOREIGN KEY (user_id) REFERENCES Users(user_id),
    FOREIGN KEY (friend_id) REFERENCES Users(user_id)
);

CREATE TABLE Likes (
    user_id INT NOT NULL,
    post_id INT NOT NULL,
    PRIMARY KEY (user_id, post_id),
    FOREIGN KEY (user_id) REFERENCES Users(user_id),
    FOREIGN KEY (post_id) REFERENCES Posts(post_id)
);

CREATE VIEW vw_public_users AS
SELECT user_id, username, created_at
FROM Users;

CREATE INDEX idx_users_username ON Users(username);

CREATE INDEX idx_posts_user_id ON Posts(user_id);
CREATE INDEX idx_posts_user_created ON Posts(user_id, created_at DESC);

CREATE INDEX idx_likes_post_id ON Likes(post_id);

CREATE PROCEDURE sp_create_post(
    IN p_user_id INT,
    IN p_content TEXT
)
BEGIN
    IF EXISTS (SELECT 1 FROM Users WHERE user_id = p_user_id) THEN
        INSERT INTO Posts (user_id, content) VALUES (p_user_id, p_content);
    ELSE
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'User does not exist';
    END IF;
END;

CREATE VIEW vw_recent_posts AS
SELECT p.post_id, p.user_id, p.content, p.created_at, u.username
FROM Posts p
JOIN Users u ON p.user_id = u.user_id
WHERE p.created_at >= NOW() - INTERVAL 7 DAY
ORDER BY p.created_at DESC;

CREATE PROCEDURE sp_count_posts(
    IN p_user_id INT,
    OUT p_total INT
)
BEGIN
    SELECT COUNT(*) INTO p_total
    FROM Posts
    WHERE user_id = p_user_id;
END;

CREATE VIEW vw_active_users AS
SELECT user_id, username, created_at
FROM Users
WHERE created_at >= NOW() - INTERVAL 30 DAY
WITH CHECK OPTION;

CREATE PROCEDURE sp_add_friend(
    IN p_user_id INT,
    IN p_friend_id INT
)
BEGIN
    IF p_user_id = p_friend_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot add yourself as friend';
    ELSEIF NOT EXISTS (SELECT 1 FROM Users WHERE user_id = p_user_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Sender user does not exist';
    ELSEIF NOT EXISTS (SELECT 1 FROM Users WHERE user_id = p_friend_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Receiver user does not exist';
    ELSEIF EXISTS (SELECT 1 FROM Friends WHERE user_id = p_user_id AND friend_id = p_friend_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Friend request already exists';
    ELSE
        INSERT INTO Friends (user_id, friend_id, status)
        VALUES (p_user_id, p_friend_id, 'pending');
    END IF;
END;

CREATE PROCEDURE sp_suggest_friends(
    IN p_user_id INT,
    INOUT p_limit INT
)
BEGIN
    IF p_limit IS NULL OR p_limit <= 0 THEN
        SET p_limit = 5;
    END IF;

    SELECT u.user_id, u.username
    FROM Users u
    WHERE u.user_id != p_user_id
    AND NOT EXISTS (
        SELECT 1 FROM Friends 
        WHERE (user_id = p_user_id AND friend_id = u.user_id)
           OR (user_id = u.user_id AND friend_id = p_user_id)
    )
    ORDER BY RAND()
    LIMIT p_limit;
END;

CREATE VIEW vw_top_posts AS
SELECT p.post_id, p.content, p.created_at, u.username, COUNT(l.user_id) AS like_count
FROM Posts p
JOIN Users u ON p.user_id = u.user_id
LEFT JOIN Likes l ON p.post_id = l.post_id
GROUP BY p.post_id
ORDER BY like_count DESC
LIMIT 5;

CREATE PROCEDURE sp_add_comment(
    IN p_user_id INT,
    IN p_post_id INT,
    IN p_content TEXT
)
BEGIN
    DECLARE v_user_exists INT DEFAULT 0;
    DECLARE v_post_exists INT DEFAULT 0;

    SELECT COUNT(*) INTO v_user_exists FROM Users WHERE user_id = p_user_id;
    SELECT COUNT(*) INTO v_post_exists FROM Posts WHERE post_id = p_post_id;

    IF v_user_exists = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'User does not exist';
    ELSEIF v_post_exists = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Post does not exist';
    ELSE
        INSERT INTO Comments (post_id, user_id, content)
        VALUES (p_post_id, p_user_id, p_content);
    END IF;
END;

CREATE VIEW vw_post_comments AS
SELECT 
    c.comment_id,
    c.post_id,
    c.content,
    c.created_at,
    u.username AS commenter
FROM Comments c
JOIN Users u ON c.user_id = u.user_id
ORDER BY c.created_at DESC;

CREATE PROCEDURE sp_like_post(
    IN p_user_id INT,
    IN p_post_id INT
)
BEGIN
    IF EXISTS (SELECT 1 FROM Likes WHERE user_id = p_user_id AND post_id = p_post_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'You have already liked this post';
    ELSE
        INSERT INTO Likes (user_id, post_id) VALUES (p_user_id, p_post_id);
    END IF;
END;

CREATE VIEW vw_post_likes AS
SELECT 
    post_id,
    COUNT(user_id) AS like_count
FROM Likes
GROUP BY post_id;

CREATE PROCEDURE sp_search_social(
    IN p_option INT,
    IN p_keyword VARCHAR(100)
)
BEGIN
    IF p_option = 1 THEN
        SELECT user_id, username, email, created_at
        FROM Users
        WHERE username LIKE CONCAT('%', p_keyword, '%');
    ELSEIF p_option = 2 THEN
        SELECT p.post_id, p.content, p.created_at, u.username
        FROM Posts p
        JOIN Users u ON p.user_id = u.user_id
        WHERE p.content LIKE CONCAT('%', p_keyword, '%')
        ORDER BY p.created_at DESC;
    ELSE
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid option. Use 1 for users, 2 for posts.';
    END IF;
END;
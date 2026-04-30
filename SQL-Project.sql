CREATE TABLE olist_customers_dataset (
    customer_id VARCHAR2(50) PRIMARY KEY,
    customer_unique_id VARCHAR2(50),
    customer_zip_code_prefix NUMBER,
    customer_city VARCHAR2(100),
    customer_state VARCHAR2(10)
);

CREATE TABLE olist_geolocation_dataset (
    geolocation_zip_code_prefix NUMBER,
    geolocation_lat NUMBER,
    geolocation_lng NUMBER,
    geolocation_city VARCHAR2(100),
    geolocation_state VARCHAR2(10)
);

CREATE TABLE olist_orders_dataset (
    order_id VARCHAR2(50) PRIMARY KEY,
    customer_id VARCHAR2(50),
    order_status VARCHAR2(20),
    order_purchase_timestamp DATE,
    order_approved_at DATE,
    order_delivered_carrier_date DATE,
    order_delivered_customer_date DATE,
    order_estimated_delivery_date DATE,

    CONSTRAINT fk_orders_customer
    FOREIGN KEY (customer_id)
    REFERENCES olist_customers_dataset(customer_id)
);

CREATE TABLE olist_order_items_dataset (
    order_id VARCHAR2(50),
    order_item_id NUMBER,
    product_id VARCHAR2(50),
    seller_id VARCHAR2(50),
    shipping_limit_date DATE,
    price NUMBER,
    freight_value NUMBER,

    CONSTRAINT pk_order_items 
    PRIMARY KEY (order_id, order_item_id),

    CONSTRAINT fk_items_order
    FOREIGN KEY (order_id)
    REFERENCES olist_orders_dataset(order_id)
);

CREATE TABLE olist_order_payments_dataset (
    order_id VARCHAR2(50),
    payment_sequential NUMBER,
    payment_type VARCHAR2(20),
    payment_installments NUMBER,
    payment_value NUMBER,

    CONSTRAINT pk_payments 
    PRIMARY KEY (order_id, payment_sequential),

    CONSTRAINT fk_payments_order
    FOREIGN KEY (order_id)
    REFERENCES olist_orders_dataset(order_id)
);

CREATE TABLE olist_order_reviews_dataset (
    review_id VARCHAR2(50) PRIMARY KEY,
    order_id VARCHAR2(50),
    review_score NUMBER,
    review_comment_title VARCHAR2(255),
    review_comment_message VARCHAR2(1000),
    review_creation_date DATE,
    review_answer_timestamp DATE,

    CONSTRAINT fk_reviews_order
    FOREIGN KEY (order_id)
    REFERENCES olist_orders_dataset(order_id)
);

CREATE TABLE olist_products_dataset (
    product_id VARCHAR2(50) PRIMARY KEY,
    product_category_name VARCHAR2(100),
    product_name_lenght NUMBER,
    product_description_lenght NUMBER,
    product_photos_qty NUMBER,
    product_weight_g NUMBER,
    product_length_cm NUMBER,
    product_height_cm NUMBER,
    product_width_cm NUMBER
);

CREATE TABLE olist_sellers_dataset (
    seller_id VARCHAR2(50) PRIMARY KEY,
    seller_zip_code_prefix NUMBER,
    seller_city VARCHAR2(100),
    seller_state VARCHAR2(10)
);

CREATE TABLE product_category_name_translation (
    product_category_name VARCHAR2(100) PRIMARY KEY,
    product_category_name_english VARCHAR2(100)
);

-- order_items → products
ALTER TABLE olist_order_items_dataset
ADD CONSTRAINT fk_items_product
FOREIGN KEY (product_id)
REFERENCES olist_products_dataset(product_id);

-- order_items → sellers
ALTER TABLE olist_order_items_dataset
ADD CONSTRAINT fk_items_seller
FOREIGN KEY (seller_id)
REFERENCES olist_sellers_dataset(seller_id);

-- products → category translation
ALTER TABLE olist_products_dataset
ADD CONSTRAINT fk_products_category
FOREIGN KEY (product_category_name)
REFERENCES product_category_name_translation(product_category_name);



/*TASK1*/
WITH seller_revenue AS (
    SELECT 
        seller_id,
        SUM(price) AS total_revenue
    FROM olist_order_items_dataset
    GROUP BY seller_id
),
avg_revenue AS (
    SELECT AVG(total_revenue) AS avg_rev
    FROM seller_revenue
)
SELECT *
FROM seller_revenue
WHERE total_revenue > (SELECT avg_rev FROM avg_revenue);



/* TAKS2*/
SELECT 
    oi.product_id,
    TO_CHAR(o.order_purchase_timestamp, 'YYYY-MM') AS month,
    SUM(oi.price) AS monthly_sales
FROM olist_order_items_dataset oi
JOIN olist_orders_dataset o
ON oi.order_id = o.order_id
GROUP BY oi.product_id, TO_CHAR(o.order_purchase_timestamp, 'YYYY-MM')
ORDER BY oi.product_id, month;



WITH sales_with_prev AS (
    SELECT 
        oi.product_id,
        TO_CHAR(o.order_purchase_timestamp, 'YYYY-MM') AS month,
        SUM(oi.price) AS monthly_sales,
        LAG(SUM(oi.price)) OVER (
            PARTITION BY oi.product_id 
            ORDER BY TO_CHAR(o.order_purchase_timestamp, 'YYYY-MM')
        ) AS prev_sales
    FROM olist_order_items_dataset oi
    JOIN olist_orders_dataset o
        ON oi.order_id = o.order_id
    GROUP BY oi.product_id, TO_CHAR(o.order_purchase_timestamp, 'YYYY-MM')
)
SELECT 
    product_id,
    month,
    monthly_sales,
    CASE 
        WHEN prev_sales IS NULL THEN 'first month'
        WHEN monthly_sales > prev_sales THEN 'increasing'
        WHEN monthly_sales < prev_sales THEN 'decreasing'
        ELSE 'stable'
    END AS trend
FROM sales_with_prev
ORDER BY product_id, month;



/* TASK3 */

SELECT *
FROM (
    SELECT 
        p.product_category_name,
        SUM(oi.price) AS total_revenue,
        COUNT(DISTINCT oi.order_id) AS order_count
    FROM olist_order_items_dataset oi
    JOIN olist_products_dataset p
        ON oi.product_id = p.product_id
    GROUP BY p.product_category_name
)
ORDER BY total_revenue DESC
FETCH FIRST 10 ROWS ONLY;



/*TASK4*/

SELECT 
    r.review_score,
    Trunc(AVG(o.order_delivered_customer_date - o.order_purchase_timestamp),2) AS avg_delivery_days
FROM olist_orders_dataset o
JOIN olist_order_reviews_dataset r
ON o.order_id = r.order_id
WHERE o.order_delivered_customer_date IS NOT NULL
GROUP BY r.review_score
ORDER BY r.review_score;



/* TASK5*/

SELECT *
FROM (
    SELECT 
        c.customer_city,
        oi.product_id,
        p.product_category_name,
        COUNT(*) AS sales_count,
        ROW_NUMBER() OVER (
            PARTITION BY c.customer_city 
            ORDER BY COUNT(*) DESC
        ) AS rn
    FROM olist_orders_dataset o
    JOIN olist_customers_dataset c
        ON o.customer_id = c.customer_id
    JOIN olist_order_items_dataset oi
        ON o.order_id = oi.order_id
    JOIN olist_products_dataset p
        ON oi.product_id = p.product_id
    GROUP BY 
        c.customer_city, 
        p.product_category_name,
        oi.product_id
)
WHERE rn = 1;



/*Task6*/

WITH seller_revenue AS (
    SELECT 
        seller_id,
        SUM(price + freight_value) AS revenue
    FROM olist_order_items_dataset
    GROUP BY seller_id
),
top10 AS (
    SELECT *
    FROM seller_revenue
    ORDER BY revenue DESC
    FETCH FIRST 10 ROWS ONLY
),
total AS (
    SELECT SUM(revenue) AS total_rev FROM seller_revenue
)
SELECT 
    trunc((SELECT SUM(revenue) FROM top10) / (SELECT total_rev FROM total) * 100,2) AS percentage_share
FROM dual;  


/*TASK7*/
WITH customer_orders AS (
    SELECT 
        customer_id,
MIN(order_purchase_timestamp) AS first_order_date, 
        COUNT(order_id) AS order_count
    FROM olist_orders_dataset
    GROUP BY customer_id
)
SELECT 
    SUM(CASE WHEN order_count = 1 THEN 1 ELSE 0 END) AS one_order,
    SUM(CASE WHEN order_count >= 2 THEN 1 ELSE 0 END) AS repeat_customers
FROM customer_orders;


/*TASK8*/

WITH order_seller AS (
    SELECT 
        o.order_id,
        oi.seller_id,
        o.order_delivered_customer_date,
        o.order_estimated_delivery_date,
        (o.order_delivered_customer_date - o.order_estimated_delivery_date) AS delay_days
    FROM olist_orders_dataset o
    JOIN olist_order_items_dataset oi
        ON o.order_id = oi.order_id
    WHERE o.order_delivered_customer_date IS NOT NULL
),
delays AS (
    SELECT 
        seller_id,
        delay_days,
        CASE 
            WHEN delay_days > 0 THEN 1 ELSE 0 
        END AS is_delayed
    FROM order_seller
),
seller_delay AS (
    SELECT 
        seller_id,
        SUM(is_delayed) AS delayed_orders,
        COUNT(*) AS total_orders,
        AVG(delay_days) AS avg_delay_days
    FROM delays
    GROUP BY seller_id
)
SELECT 
    seller_id,
    delayed_orders,
    total_orders,
    ROUND(delayed_orders * 100.0 / total_orders, 2) AS delay_percentage,
    ROUND(avg_delay_days, 2) AS avg_delay_days
FROM seller_delay
ORDER BY delay_percentage DESC;






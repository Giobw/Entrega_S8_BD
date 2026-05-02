ALTER SESSION SET "_ORACLE_SCRIPT"=true;

-- Creación de Roles según requerimientos
CREATE ROLE PRY2205_ROL_D;
CREATE ROLE PRY2205_ROL_P;

-- Asignación de Privilegios a los Roles (Principio de menor privilegio)
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE ANY INDEX, CREATE SYNONYM, CREATE PUBLIC SYNONYM TO PRY2205_ROL_D;
GRANT CREATE SESSION, CREATE VIEW, CREATE PROFILE, CREATE USER TO PRY2205_ROL_P;

-- Creación de Usuarios con sus Tablespaces y Cuotas
CREATE USER PRY2205_USER1
IDENTIFIED BY "User1_Admin_2024"
DEFAULT TABLESPACE USERS
TEMPORARY TABLESPACE TEMP
QUOTA UNLIMITED ON USERS;

CREATE USER PRY2205_USER2
IDENTIFIED BY "User2_Dev_2024"
DEFAULT TABLESPACE USERS
TEMPORARY TABLESPACE TEMP
QUOTA UNLIMITED ON USERS;

-- Asignación de Roles a Usuarios
GRANT PRY2205_ROL_D TO PRY2205_USER1;
GRANT PRY2205_ROL_P TO PRY2205_USER2;


-- =========================================================================
-- USUARIO PRY2205_USER1
-- =========================================================================

-- Creación de Sinónimos Públicos (CASO 1) para enmascarar nombres a otros usuarios
CREATE OR REPLACE PUBLIC SYNONYM SYN_PACIENTE FOR PRY2205_USER1.PACIENTE;
CREATE OR REPLACE PUBLIC SYNONYM SYN_SALUD FOR PRY2205_USER1.SALUD;
CREATE OR REPLACE PUBLIC SYNONYM SYN_SIST_SALUD FOR PRY2205_USER1.SISTEMA_SALUD;
CREATE OR REPLACE PUBLIC SYNONYM SYN_BONO_CONSULTA FOR PRY2205_USER1.BONO_CONSULTA;

-- Creación de Sinónimos Privados para uso del propio usuario (CASO 3)
CREATE OR REPLACE SYNONYM P_SYN_MEDICO FOR PRY2205_USER1.MEDICO;
CREATE OR REPLACE SYNONYM P_SYN_CARGO FOR PRY2205_USER1.CARGO;

-- Otorgar privilegios de lectura sobre tablas estrictamente necesarias al USER2
GRANT SELECT ON PRY2205_USER1.PACIENTE TO PRY2205_USER2;
GRANT SELECT ON PRY2205_USER1.SALUD TO PRY2205_USER2;
GRANT SELECT ON PRY2205_USER1.SISTEMA_SALUD TO PRY2205_USER2;
GRANT SELECT ON PRY2205_USER1.BONO_CONSULTA TO PRY2205_USER2;

-- Creación de Índice para optimizar el plan de ejecución
-- Mejora el rendimiento (cambia de FULL a INDEX) en el JOIN a través de la FK
CREATE INDEX IDX_MEDICO_CARGO ON PRY2205_USER1.MEDICO(car_id);

--Creación de Vista Editable (Simulación aumento de sueldo)
CREATE OR REPLACE VIEW VW_AUM_MEDICO_X_CARGO AS
SELECT 
    TO_CHAR(M.rut_med, 'FM09G999G999') || '-' || M.dv_run AS RUT_MEDICO,
    C.nombre AS CARGO,
    TO_CHAR(M.sueldo_base, 'FM9G999G999') AS SUELDO_ACTUAL,
    TO_CHAR(ROUND(M.sueldo_base * 1.15), 'FM9G999G999') AS SUELDO_AUMENTADO
FROM P_SYN_MEDICO M
JOIN P_SYN_CARGO C ON M.car_id = C.car_id
WHERE LOWER(C.nombre) LIKE '%atención%'
ORDER BY ROUND(M.sueldo_base * 1.15) DESC;


-- =========================================================================
-- USUARIO PRY2205_USER2
-- =========================================================================

--Creación de Vista de Lectura (Recálculo de costos paramétrico)
CREATE OR REPLACE VIEW VW_RECALCULO_COSTOS AS
SELECT 
    TO_CHAR(P.pac_run, 'FM99G999G999') || '-' || P.dv_run AS RUT_PACIENTE,
    P.pnombre || ' ' || P.apaterno || ' ' || P.amaterno AS NOMBRE_PACIENTE,
    SS.descripcion AS SISTEMA_SALUD,
    TO_CHAR(B.costo, 'FM$99G999') AS COSTO,
    B.hr_consulta AS HORARIO_ATENCION,
    TO_CHAR(B.fecha_bono, 'MM-YYYY') AS FECHA_CONSULTA,
    TO_CHAR(
        CASE 
            WHEN B.costo BETWEEN 15000 AND 25000 THEN ROUND(B.costo * 1.15)
            WHEN B.costo > 25000 THEN ROUND(B.costo * 1.20)
            ELSE ROUND(B.costo)
        END, 'FM$99G999'
    ) AS REAJUSTE
FROM SYN_BONO_CONSULTA B
JOIN SYN_PACIENTE P ON B.pac_run = P.pac_run
JOIN SYN_SALUD S ON P.sal_id = S.sal_id
JOIN SYN_SIST_SALUD SS ON S.tipo_sal_id = SS.tipo_sal_id
WHERE B.hr_consulta > '17:15'
  -- Filtro de fecha paramétrico: Año anterior al de ejecución del reporte
  AND EXTRACT(YEAR FROM B.fecha_bono) = EXTRACT(YEAR FROM SYSDATE) - 1
  -- Uso de Subconsulta para filtrar pacientes exclusivos de Isapre y Fonasa
  AND SS.tipo_sal_id IN (SELECT tipo_sal_id 
                         FROM SYN_SIST_SALUD 
                         WHERE UPPER(descripcion) IN ('ISAPRE', 'FONASA'))
ORDER BY B.fecha_bono ASC, P.pac_run ASC
WITH READ ONLY;
-- SIXT | Physical database model | SQL Server
-- Run once on a SQL Server instance. Existing database is not deleted.
USE master;
GO
IF DB_ID(N'SIXT') IS NULL CREATE DATABASE SIXT;
GO
USE SIXT;
GO
SET XACT_ABORT ON;
BEGIN TRY
BEGIN TRANSACTION;
CREATE TABLE dbo.Roles (RoleID int IDENTITY PRIMARY KEY, Name nvarchar(50) NOT NULL UNIQUE);
CREATE TABLE dbo.Users (UserID int IDENTITY PRIMARY KEY, RoleID int NOT NULL REFERENCES dbo.Roles(RoleID), Username nvarchar(100) NOT NULL UNIQUE, PasswordHash nvarchar(255) NOT NULL, IsActive bit NOT NULL DEFAULT 1);
CREATE TABLE dbo.Countries (CountryID int IDENTITY PRIMARY KEY, Name nvarchar(100) NOT NULL UNIQUE, ISOCode char(2) NOT NULL UNIQUE);
CREATE TABLE dbo.Cities (CityID int IDENTITY PRIMARY KEY, CountryID int NOT NULL REFERENCES dbo.Countries(CountryID), Name nvarchar(100) NOT NULL);
CREATE TABLE dbo.Branches (BranchID int IDENTITY PRIMARY KEY, CityID int NOT NULL REFERENCES dbo.Cities(CityID), Name nvarchar(100) NOT NULL, Address nvarchar(250) NOT NULL);
CREATE TABLE dbo.Customers (CustomerID int IDENTITY PRIMARY KEY, UserID int NOT NULL UNIQUE REFERENCES dbo.Users(UserID), FirstName nvarchar(100) NOT NULL, LastName nvarchar(100) NOT NULL, Email nvarchar(254) NOT NULL UNIQUE, Phone nvarchar(30) NOT NULL, BirthDate date NOT NULL);
CREATE TABLE dbo.Employees (EmployeeID int IDENTITY PRIMARY KEY, UserID int NOT NULL UNIQUE REFERENCES dbo.Users(UserID), BranchID int NOT NULL REFERENCES dbo.Branches(BranchID), FirstName nvarchar(100) NOT NULL, LastName nvarchar(100) NOT NULL, HireDate date NOT NULL);
CREATE TABLE dbo.CarCategories (CategoryID int IDENTITY PRIMARY KEY, Code nvarchar(20) NOT NULL UNIQUE, Name nvarchar(100) NOT NULL UNIQUE, DailyRate decimal(12,2) NOT NULL CHECK (DailyRate >= 0));
CREATE TABLE dbo.Vehicles (VehicleID int IDENTITY PRIMARY KEY, CategoryID int NOT NULL REFERENCES dbo.CarCategories(CategoryID), BranchID int NOT NULL REFERENCES dbo.Branches(BranchID), RegistrationCountryID int NOT NULL REFERENCES dbo.Countries(CountryID), VIN varchar(17) NOT NULL UNIQUE CHECK (LEN(VIN)=17), RegistrationNumber nvarchar(30) NOT NULL, Brand nvarchar(80) NOT NULL, Model nvarchar(80) NOT NULL, Status varchar(20) NOT NULL DEFAULT 'Available' CHECK (Status IN ('Available','Rented','Maintenance','Inactive')), CONSTRAINT UQ_Vehicles_Registration UNIQUE (RegistrationCountryID,RegistrationNumber));
CREATE TABLE dbo.Reservations (ReservationID int IDENTITY PRIMARY KEY, CustomerID int NOT NULL REFERENCES dbo.Customers(CustomerID), CategoryID int NOT NULL REFERENCES dbo.CarCategories(CategoryID), PickupBranchID int NOT NULL REFERENCES dbo.Branches(BranchID), ReturnBranchID int NOT NULL REFERENCES dbo.Branches(BranchID), ReservationNumber nvarchar(40) NOT NULL UNIQUE, CreatedAt datetime2(0) NOT NULL DEFAULT SYSDATETIME(), StartDateTime datetime2(0) NOT NULL, EndDateTime datetime2(0) NOT NULL, Status varchar(20) NOT NULL DEFAULT 'Pending' CHECK (Status IN ('Pending','Confirmed','Cancelled','Fulfilled','NoShow')), AgreedDailyRate decimal(12,2) NOT NULL CHECK (AgreedDailyRate >= 0), CONSTRAINT CK_Reservations_Dates CHECK (EndDateTime > StartDateTime));
CREATE TABLE dbo.Rentals (RentalID int IDENTITY PRIMARY KEY, ReservationID int NOT NULL UNIQUE REFERENCES dbo.Reservations(ReservationID), VehicleID int NOT NULL REFERENCES dbo.Vehicles(VehicleID), EmployeeID int NOT NULL REFERENCES dbo.Employees(EmployeeID), ContractNumber nvarchar(40) NOT NULL UNIQUE, PickupDateTime datetime2(0) NULL, ReturnDateTime datetime2(0) NULL, Status varchar(20) NOT NULL DEFAULT 'Scheduled' CHECK (Status IN ('Scheduled','Active','Completed','Cancelled')), TotalPrice decimal(12,2) NULL CHECK (TotalPrice >= 0), AgreedDailyRate decimal(12,2) NOT NULL CHECK (AgreedDailyRate >= 0), CONSTRAINT CK_Rentals_Dates CHECK (ReturnDateTime IS NULL OR (PickupDateTime IS NOT NULL AND ReturnDateTime > PickupDateTime)), CONSTRAINT CK_Rentals_Active CHECK (Status <> 'Active' OR (PickupDateTime IS NOT NULL AND ReturnDateTime IS NULL)), CONSTRAINT CK_Rentals_Completed CHECK (Status <> 'Completed' OR (PickupDateTime IS NOT NULL AND ReturnDateTime IS NOT NULL AND TotalPrice IS NOT NULL)));
CREATE TABLE dbo.Payments (PaymentID int IDENTITY PRIMARY KEY, RentalID int NOT NULL REFERENCES dbo.Rentals(RentalID), Amount decimal(12,2) NOT NULL CHECK (Amount > 0), PaymentDate datetime2(0) NOT NULL DEFAULT SYSDATETIME(), Method nvarchar(30) NOT NULL, Status varchar(20) NOT NULL DEFAULT 'Pending' CHECK (Status IN ('Pending','Completed','Failed')));
CREATE TABLE dbo.Services (ServiceID int IDENTITY PRIMARY KEY, Name nvarchar(100) NOT NULL, Price decimal(12,2) NOT NULL CHECK (Price >= 0), Description nvarchar(500) NULL);
CREATE TABLE dbo.RentalServices (RentalID int NOT NULL REFERENCES dbo.Rentals(RentalID), ServiceID int NOT NULL REFERENCES dbo.Services(ServiceID), Quantity int NOT NULL CHECK (Quantity > 0), UnitPrice decimal(12,2) NOT NULL CHECK (UnitPrice >= 0), CONSTRAINT PK_RentalServices PRIMARY KEY (RentalID,ServiceID));
CREATE INDEX IX_Reservations_Customer ON dbo.Reservations(CustomerID);
CREATE INDEX IX_Reservations_Category_Branch_Dates ON dbo.Reservations(CategoryID,PickupBranchID,StartDateTime,EndDateTime);
CREATE INDEX IX_Rentals_Vehicle ON dbo.Rentals(VehicleID);
CREATE INDEX IX_Payments_Rental ON dbo.Payments(RentalID);
COMMIT;
END TRY
BEGIN CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
THROW;
END CATCH;
GO
-- Verify the schema. Expected: 14 tables, 78 columns, 19 foreign keys.
SELECT name AS TableName FROM sys.tables ORDER BY name;
SELECT (SELECT COUNT(*) FROM sys.tables WHERE is_ms_shipped=0) AS TableCount,
(SELECT COUNT(*) FROM sys.columns c JOIN sys.tables t ON c.object_id=t.object_id WHERE t.is_ms_shipped=0) AS ColumnCount,
(SELECT COUNT(*) FROM sys.foreign_keys) AS ForeignKeyCount;
GO
-- Cross-table rules (overlap, profile exclusivity, availability and status transitions)
-- will be implemented in the next SQL programming stage. No test data inserted yet.

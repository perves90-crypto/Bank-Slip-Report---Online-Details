# Distributor Bank Payment Management System

A web application foundation for distributor bank payment entry, master data, role-scoped reporting and Excel exports.

## Current status
- Initial UI prototype only.
- WhatsApp-style payment message parser runs in the browser.
- Payment records are stored in this browser's local storage for preview only.
- No Firebase project/configuration is connected yet.
- This prototype is NOT production-ready and does not provide real authentication, cloud storage, or server-enforced access control.

## Run
Open `index.html` in a modern browser, or enable GitHub Pages after reviewing the repository.

## Planned production architecture
- Firebase Authentication
- Cloud Firestore
- Firebase Storage for bank slips
- Firestore Security Rules enforcing DB / SO / ASM / RSM / Admin scopes
- Multi-sheet XLSX export

Never commit Firebase service-account keys, private keys, passwords, or other secrets.

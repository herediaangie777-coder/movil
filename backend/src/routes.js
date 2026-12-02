import { Router } from 'express';
import { asyncHandler } from './errors.js';
import { requireAuth } from './middleware/auth.js';
import {
  getCurrentUser,
  login,
  register,
  requestPasswordReset,
  resetPassword,
  updateCurrentUser,
  verifyPasswordResetCode,
} from './controllers/auth.js';
import { createProduct, deactivateProduct, listProducts, updateProduct } from './controllers/products.js';
import { listLots, updateLotQuantity } from './controllers/lots.js';
import { listLocations } from './controllers/locations.js';
import { cancelSale, createSale, listSales } from './controllers/sales.js';
import { getDashboard } from './controllers/dashboard.js';
import { createUser, getUser, listUsers, setUserStatus, updateUser } from './controllers/users.js';
import {
  createRole,
  getRole,
  listAvailablePermissions,
  listRoles,
  setRoleStatus,
  updateRole,
} from './controllers/roles.js';
import {
  createClient,
  getClient,
  listClients,
  setClientStatus,
  updateClient,
} from './controllers/clients.js';
import {
  cancelProduction,
  addProductionDetail,
  createProduction,
  finalizeProduction,
  getProduction,
  listProduction,
  updateProduction,
} from './controllers/production.js';
import {
  cancelPurchase,
  createPurchase,
  getPurchase,
  listPurchases,
} from './controllers/purchases.js';
import {
  createCategory,
  getCategory,
  listCategories,
  setCategoryStatus,
  updateCategory,
} from './controllers/categories.js';

export const publicRoutes = Router();
publicRoutes.post('/auth/login', asyncHandler(login));
publicRoutes.post('/auth/register', asyncHandler(register));
publicRoutes.post('/auth/password/forgot', asyncHandler(requestPasswordReset));
publicRoutes.post('/auth/password/verify', asyncHandler(verifyPasswordResetCode));
publicRoutes.post('/auth/password/reset', asyncHandler(resetPassword));
publicRoutes.get('/health', (req, res) => res.json({ status: 'ok' }));

const router = Router();
router.use(requireAuth);
router.get('/auth/me', asyncHandler(getCurrentUser));
router.put('/auth/me', asyncHandler(updateCurrentUser));
router.get('/productos', asyncHandler(listProducts));
router.post('/productos', asyncHandler(createProduct));
router.put('/productos/:id', asyncHandler(updateProduct));
router.delete('/productos/:id', asyncHandler(deactivateProduct));
router.get('/lotes', asyncHandler(listLots));
router.patch('/lotes/:id/cantidad', asyncHandler(updateLotQuantity));
router.get('/ubicaciones', asyncHandler(listLocations));
router.get('/ventas', asyncHandler(listSales));
router.post('/ventas', asyncHandler(createSale));
router.post('/ventas/:id/anular', asyncHandler(cancelSale));
router.get('/dashboard', asyncHandler(getDashboard));
router.get('/usuarios', asyncHandler(listUsers));
router.get('/usuarios/:id', asyncHandler(getUser));
router.post('/usuarios', asyncHandler(createUser));
router.put('/usuarios/:id', asyncHandler(updateUser));
router.patch('/usuarios/:id/estado', asyncHandler(setUserStatus));
router.get('/roles/permisos-disponibles', asyncHandler(listAvailablePermissions));
router.get('/roles', asyncHandler(listRoles));
router.get('/roles/:id', asyncHandler(getRole));
router.post('/roles', asyncHandler(createRole));
router.put('/roles/:id', asyncHandler(updateRole));
router.patch('/roles/:id/estado', asyncHandler(setRoleStatus));
router.get('/clientes', asyncHandler(listClients));
router.get('/clientes/:numero_documento', asyncHandler(getClient));
router.post('/clientes', asyncHandler(createClient));
router.put('/clientes/:numero_documento', asyncHandler(updateClient));
router.patch('/clientes/:numero_documento/estado', asyncHandler(setClientStatus));
router.get('/produccion', asyncHandler(listProduction));
router.get('/produccion/:id', asyncHandler(getProduction));
router.post('/produccion', asyncHandler(createProduction));
router.put('/produccion/:id', asyncHandler(updateProduction));
router.post('/produccion/:id/detalles', asyncHandler(addProductionDetail));
router.post('/produccion/:id/finalizar', asyncHandler(finalizeProduction));
router.post('/produccion/:id/anular', asyncHandler(cancelProduction));
router.get('/compras', asyncHandler(listPurchases));
router.get('/compras/:id', asyncHandler(getPurchase));
router.post('/compras', asyncHandler(createPurchase));
router.post('/compras/:id/anular', asyncHandler(cancelPurchase));
router.get('/categorias', asyncHandler(listCategories));
router.get('/categorias/:id', asyncHandler(getCategory));
router.post('/categorias', asyncHandler(createCategory));
router.put('/categorias/:id', asyncHandler(updateCategory));
router.patch('/categorias/:id/estado', asyncHandler(setCategoryStatus));

export default router;

import { initializeApp } from "firebase-admin/app";

initializeApp();

export {
  createRoom,
  deleteAccount,
  heartbeat,
  joinRoom,
  kickPlayer,
  leaveRoom,
} from "./handlers/roomHandlers.js";

export {
  advanceRound,
  castVote,
  finalizeVoting,
  finishRound,
  playAgain,
  startGame,
} from "./handlers/gameHandlers.js";

export { roomMaintenanceSweep } from "./triggers/roomMaintenance.js";

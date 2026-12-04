import { z } from "zod";

const NICKNAME_REGEX = /^[\p{L}\p{N}_\s]{2,20}$/u;
const ROOM_ID_REGEX = /^[A-Za-z0-9_-]{8,64}$/;
const ROOM_CODE_REGEX = /^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$/;
const SAFE_ANSWER_REGEX = /^[\p{L}\p{N}\s'-]{0,40}$/u;

export const nicknameSchema = z
  .string()
  .trim()
  .min(2)
  .max(20)
  .regex(NICKNAME_REGEX, "Invalid nickname characters");

export const roomIdSchema = z.string().regex(ROOM_ID_REGEX, "Invalid roomId");

export const createRoomSchema = z.object({
  nickname: nicknameSchema,
  gameLanguage: z.enum(["en", "ar"]),
  totalRounds: z.number().int().min(1).max(20).default(5),
  includeHardLetters: z.boolean().default(false),
});

export const joinRoomSchema = z.object({
  code: z
    .string()
    .trim()
    .toUpperCase()
    .regex(ROOM_CODE_REGEX, "Invalid 6-character room code"),
  nickname: nicknameSchema,
});

export const roomActionSchema = z.object({
  roomId: roomIdSchema,
});

export const kickPlayerSchema = z.object({
  roomId: roomIdSchema,
  targetUid: z.string().min(1).max(128),
});

export const answerPayloadSchema = z.object({
  roomId: roomIdSchema,
  roundNumber: z.number().int().min(1).max(20),
  country: z.string().trim().max(40).regex(SAFE_ANSWER_REGEX),
  animal: z.string().trim().max(40).regex(SAFE_ANSWER_REGEX),
  name: z.string().trim().max(40).regex(SAFE_ANSWER_REGEX),
  object: z.string().trim().max(40).regex(SAFE_ANSWER_REGEX),
});

export const castVoteSchema = z.object({
  roomId: roomIdSchema,
  roundNumber: z.number().int().min(1).max(20),
  rejections: z
    .record(
      z.string().min(1).max(128),
      z.array(z.enum(["animal", "name", "object"])).max(3)
    )
    .refine((obj) => Object.keys(obj).length <= 5, "Too many vote targets"),
});

export const roundActionSchema = z.object({
  roomId: roomIdSchema,
  roundNumber: z.number().int().min(1).max(20),
});

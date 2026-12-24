// `wrangler types` does not know the secrets, because they are not in the repository.
interface Env {
  APNS_KEY: string;
  APNS_KEY_ID: string;
  APNS_TEAM_ID: string;
}
